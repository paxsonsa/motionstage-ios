import Foundation
import Network
import Observation

@Observable
final class DiscoveryService {
    var servers: [DiscoveredServer] = []
    var isSearching = false

    private var browser: NWBrowser?

    func startBrowsing() {
        guard browser == nil else { return }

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
                case .failed, .cancelled:
                    self?.isSearching = false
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
        browser?.cancel()
        browser = nil
        isSearching = false
    }

    private func updateServers(from results: Set<NWBrowser.Result>) {
        servers = results.compactMap { result -> DiscoveredServer? in
            guard case let .service(name, serviceType, domain, _) = result.endpoint else { return nil }

            let id = "\(name).\(serviceType).\(domain ?? "")"

            // Try to read the port from the mDNS TXT record (requires D1 on the server side).
            // NWTXTRecord.dictionary returns [String: String?]; the outer optional is key presence,
            // the inner optional is whether the value is a UTF-8 string (vs binary data).
            var txtPort: UInt16 = 0
            if case let .bonjour(txtRecord) = result.metadata,
               let portStr = txtRecord.dictionary["port"] ?? nil,
               let parsed = UInt16(portStr) {
                txtPort = parsed
            }

            return DiscoveredServer(
                id: id,
                name: name,
                host: name,
                port: txtPort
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
            var hasResumed = false
            
            // Timeout after 10 seconds - mDNS can be slow on busy networks
            let timeoutWorkItem = DispatchWorkItem {
                guard !hasResumed else { return }
                hasResumed = true
                connection.cancel()
                print("⚠️ Resolution timeout for \(endpoint)")
                continuation.resume(returning: nil)
            }
            queue.asyncAfter(deadline: .now() + 10.0, execute: timeoutWorkItem)
            
            connection.stateUpdateHandler = { state in
                guard !hasResumed else { return }
                
                switch state {
                case .preparing:
                    // DNS resolution is happening
                    print("🔍 Resolving \(endpoint)...")
                    
                case .ready:
                    hasResumed = true
                    timeoutWorkItem.cancel()

                    // Extract the resolved IP:port
                    if let remoteEndpoint = connection.currentPath?.remoteEndpoint,
                       case let .hostPort(host, port) = remoteEndpoint
                    {
                        let address = DiscoveryService.formatSocketAddress(host: "\(host)", port: "\(port)")
                        print("✅ Resolved to: \(address)")

                        connection.cancel()
                        continuation.resume(returning: address)
                    } else {
                        print("❌ No remote endpoint available")
                        connection.cancel()
                        continuation.resume(returning: nil)
                    }
                    
                case .failed(let error):
                    hasResumed = true
                    timeoutWorkItem.cancel()
                    connection.cancel()
                    print("❌ Resolution failed: \(error.localizedDescription)")
                    continuation.resume(returning: nil)
                    
                case .cancelled:
                    if !hasResumed {
                        hasResumed = true
                        timeoutWorkItem.cancel()
                        continuation.resume(returning: nil)
                    }
                    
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
            var hasResumed = false

            let timeoutWorkItem = DispatchWorkItem {
                guard !hasResumed else { return }
                hasResumed = true
                connection.cancel()
                print("⚠️ Fast resolution timeout for \(endpoint)")
                continuation.resume(returning: nil)
            }
            queue.asyncAfter(deadline: .now() + 2.0, execute: timeoutWorkItem)

            connection.stateUpdateHandler = { state in
                guard !hasResumed else { return }

                switch state {
                case .ready:
                    hasResumed = true
                    timeoutWorkItem.cancel()

                    if let remoteEndpoint = connection.currentPath?.remoteEndpoint,
                       case let .hostPort(host, _) = remoteEndpoint
                    {
                        let address = DiscoveryService.formatSocketAddress(host: "\(host)", port: "\(port)")
                        print("✅ Fast resolved to: \(address)")
                        connection.cancel()
                        continuation.resume(returning: address)
                    } else {
                        print("❌ Fast resolution: no remote endpoint")
                        connection.cancel()
                        continuation.resume(returning: nil)
                    }

                case .failed(let error):
                    hasResumed = true
                    timeoutWorkItem.cancel()
                    connection.cancel()
                    print("❌ Fast resolution failed: \(error.localizedDescription)")
                    continuation.resume(returning: nil)

                case .cancelled:
                    if !hasResumed {
                        hasResumed = true
                        timeoutWorkItem.cancel()
                        continuation.resume(returning: nil)
                    }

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
    static func formatSocketAddress(host: String, port: String) -> String {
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
