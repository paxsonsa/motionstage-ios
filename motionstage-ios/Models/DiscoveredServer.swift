import Foundation

struct DiscoveredServer: Identifiable, Sendable {
    let id: String
    let name: String
    let host: String
    let port: UInt16
    let certFingerprint: String?

    var address: String {
        "\(host):\(port)"
    }
}
