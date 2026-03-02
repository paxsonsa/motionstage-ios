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
        servers = results.compactMap { result in
            guard case let .service(name, type, domain, interface) = result.endpoint else { return nil }

            let id: String
            switch result.endpoint {
            case let .service(n, t, d, _):
                id = "\(n).\(t).\(d ?? "")"
            default:
                id = name
            }

            // For now, store the endpoint info; port will be resolved when connecting
            return DiscoveredServer(
                id: id,
                name: name,
                host: name,
                port: 0 // Will be resolved later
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

            // For Bonjour services, we need to briefly probe the endpoint to resolve it
            // This doesn't establish a full connection - just gets the resolved address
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
