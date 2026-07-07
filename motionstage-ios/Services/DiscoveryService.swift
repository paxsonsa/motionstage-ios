import Foundation
import Network
import Observation
import OSLog
@preconcurrency import Dispatch

private enum DiscoveryLog {
    nonisolated static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "com.motionstage.ios",
        category: "DiscoveryService"
    )
}

@Observable
final class DiscoveryService {
    var servers: [DiscoveredServer] = []
    var isSearching = false

    private var browser: NWBrowser?

    func startBrowsing() {
        guard browser == nil else { return }
        DiscoveryLog.logger.debug("Starting Bonjour browse for _motionstage._udp")

        let params = NWParameters()
        params.includePeerToPeer = true
        
        let browser = NWBrowser(
            for: .bonjour(type: "_motionstage._udp", domain: nil),
            using: params
        )

        browser.stateUpdateHandler = { [weak self] state in
            Task { @MainActor in
                switch state {
                case .ready:
                    self?.isSearching = true
                    DiscoveryLog.logger.debug("Browse state ready")
                case .failed, .cancelled:
                    self?.isSearching = false
                    DiscoveryLog.logger.warning("Browse state changed to \(String(describing: state), privacy: .public)")
                default:
                    break
                }
            }
        }

        browser.browseResultsChangedHandler = { [weak self] results, _ in
            Task { @MainActor in
                self?.updateServers(from: results)
            }
        }

        browser.start(queue: .main)
        self.browser = browser
    }

    func stopBrowsing() {
        DiscoveryLog.logger.debug("Stopping Bonjour browse")
        browser?.cancel()
        browser = nil
        isSearching = false
    }

    private func updateServers(from results: Set<NWBrowser.Result>) {
        servers = results.compactMap { result -> DiscoveredServer? in
            guard case let .service(name, serviceType, domain, _) = result.endpoint else { return nil }

            let id = "\(name).\(serviceType).\(domain)"

            // Try to read the port and cert fingerprint from the mDNS TXT record.
            // NWTXTRecord.dictionary returns [String: String?]; the outer optional is key presence,
            // the inner optional is whether the value is a UTF-8 string (vs binary data).
            var txtPort: UInt16 = 0
            var certFingerprint: String? = nil
            if case let .bonjour(txtRecord) = result.metadata {
                let parsed = DiscoveryService.parseTXTRecord(
                    port: txtRecord.dictionary["port"] ?? nil,
                    certFingerprint: txtRecord.dictionary["cert_fp"] ?? nil
                )
                txtPort = parsed.port
                certFingerprint = parsed.certFingerprint
            }

            return DiscoveredServer(
                id: id,
                name: name,
                host: name,
                port: txtPort,
                certFingerprint: certFingerprint
            )
        }
    }

    func resolve(_ server: DiscoveredServer) async -> String? {
        guard let browser else { return nil }

        // Find the matching service result
        for result in browser.browseResults {
            guard case let .service(name, _, _, _) = result.endpoint, name == server.name else {
                continue
            }

            if server.port != 0 {
                // Fast path: port is known from TXT record — resolve DNS only (2s timeout),
                // then combine with the known port instead of extracting from the connection.
                return await resolveEndpointWithKnownPort(result.endpoint, port: server.port)
            }

            // Slow path: probe the endpoint to extract both host and port (10s timeout).
            return await resolveEndpoint(result.endpoint)
        }

        return nil
    }

    private func resolveEndpoint(_ endpoint: NWEndpoint) async -> String? {
        await withCheckedContinuation { continuation in
            let params = NWParameters.udp
            params.includePeerToPeer = true
            
            let connection = NWConnection(to: endpoint, using: params)
            
            let queue = DispatchQueue(label: "com.motionstage.resolve.\(UUID().uuidString)")
            let gate = ResolutionGate()
            
            // Timeout after 10 seconds - mDNS can be slow on busy networks
            let timeoutWorkItem = DispatchWorkItem {
                guard gate.tryResume() else { return }
                connection.cancel()
                DiscoveryLog.logger.warning("Resolution timeout endpoint=\(String(describing: endpoint), privacy: .public)")
                continuation.resume(returning: nil)
            }
            queue.asyncAfter(deadline: .now() + 10.0, execute: timeoutWorkItem)
            
            connection.stateUpdateHandler = { state in
                switch state {
                case .preparing:
                    // DNS resolution is happening
                    DiscoveryLog.logger.debug("Resolving endpoint=\(String(describing: endpoint), privacy: .public)")
                    
                case .ready:
                    guard gate.tryResume() else { return }

                    // Extract the resolved IP:port
                    if let remoteEndpoint = connection.currentPath?.remoteEndpoint,
                       case let .hostPort(host, port) = remoteEndpoint
                    {
                        let address = DiscoveryService.formatSocketAddress(host: "\(host)", port: "\(port)")
                        DiscoveryLog.logger.debug("Resolved endpoint to address=\(address, privacy: .public)")

                        connection.cancel()
                        continuation.resume(returning: address)
                    } else {
                        DiscoveryLog.logger.warning("Resolution ready but no remote endpoint available")
                        connection.cancel()
                        continuation.resume(returning: nil)
                    }
                    
                case .failed(let error):
                    guard gate.tryResume() else { return }
                    connection.cancel()
                    DiscoveryLog.logger.warning("Resolution failed error=\(error.localizedDescription, privacy: .public)")
                    continuation.resume(returning: nil)
                    
                case .cancelled:
                    guard gate.tryResume() else { return }
                    continuation.resume(returning: nil)
                    
                default:
                    break
                }
            }
            
            connection.start(queue: queue)
        }
    }

    /// Fast resolution path: resolves the DNS host from a Bonjour endpoint and combines it
    /// with a port that is already known (from the mDNS TXT record). Uses a 2s timeout.
    private func resolveEndpointWithKnownPort(_ endpoint: NWEndpoint, port: UInt16) async -> String? {
        await withCheckedContinuation { continuation in
            let params = NWParameters.udp
            params.includePeerToPeer = true

            let connection = NWConnection(to: endpoint, using: params)

            let queue = DispatchQueue(label: "com.motionstage.resolve-fast.\(UUID().uuidString)")
            let gate = ResolutionGate()

            let timeoutWorkItem = DispatchWorkItem {
                guard gate.tryResume() else { return }
                connection.cancel()
                DiscoveryLog.logger.warning(
                    "Fast resolution timeout endpoint=\(String(describing: endpoint), privacy: .public)"
                )
                continuation.resume(returning: nil)
            }
            queue.asyncAfter(deadline: .now() + 2.0, execute: timeoutWorkItem)

            connection.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    guard gate.tryResume() else { return }

                    if let remoteEndpoint = connection.currentPath?.remoteEndpoint,
                       case let .hostPort(host, _) = remoteEndpoint
                    {
                        let address = DiscoveryService.formatSocketAddress(host: "\(host)", port: "\(port)")
                        DiscoveryLog.logger.debug("Fast resolved endpoint to address=\(address, privacy: .public)")
                        connection.cancel()
                        continuation.resume(returning: address)
                    } else {
                        DiscoveryLog.logger.warning("Fast resolution ready but no remote endpoint")
                        connection.cancel()
                        continuation.resume(returning: nil)
                    }

                case .failed(let error):
                    guard gate.tryResume() else { return }
                    connection.cancel()
                    DiscoveryLog.logger.warning("Fast resolution failed error=\(error.localizedDescription, privacy: .public)")
                    continuation.resume(returning: nil)

                case .cancelled:
                    guard gate.tryResume() else { return }
                    continuation.resume(returning: nil)

                default:
                    break
                }
            }

            connection.start(queue: queue)
        }
    }

    /// Formats a resolved host + port into a string Rust's `SocketAddr::from_str()` can parse.
    /// - Strips IPv6 zone/scope IDs (e.g. `fe80::1%en0` → `fe80::1`)
    /// - Wraps IPv6 addresses in brackets (`[fe80::1]:7788`)
    /// - Leaves IPv4 addresses unchanged (`192.168.1.10:7788`)
    /// Pure parse of the mDNS TXT record fields into a port + optional cert
    /// fingerprint. A non-numeric/absent port maps to 0 (unknown → resolve the
    /// slow path); an empty fingerprint maps to `nil` (no pinning).
    nonisolated static func parseTXTRecord(
        port portValue: String?,
        certFingerprint fingerprintValue: String?
    ) -> (port: UInt16, certFingerprint: String?) {
        let port = portValue.flatMap { UInt16($0) } ?? 0
        let fingerprint = fingerprintValue.flatMap { $0.isEmpty ? nil : $0 }
        return (port, fingerprint)
    }

    nonisolated static func formatSocketAddress(host: String, port: String) -> String {
        // Strip scope ID (e.g. "%en0") that Rust cannot handle
        let bareHost = host.components(separatedBy: "%").first ?? host

        // Detect IPv6: contains a colon in the bare host
        if bareHost.contains(":") {
            return "[\(bareHost)]:\(port)"
        } else {
            return "\(bareHost):\(port)"
        }
    }
}

private final class ResolutionGate: @unchecked Sendable {
    private let lock = NSLock()
    nonisolated(unsafe) private var resumed = false

    nonisolated func tryResume() -> Bool {
        lock.lock()
        defer { lock.unlock() }

        if resumed {
            return false
        }
        resumed = true
        return true
    }
}
