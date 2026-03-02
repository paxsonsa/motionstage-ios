import Foundation

enum ConnectionState: Equatable, Sendable {
    case disconnected
    case connecting
    case connected(sessionID: String)
    case error(String)

    var isConnected: Bool {
        if case .connected = self { return true }
        return false
    }
}

enum TrackingMode: String, CaseIterable, Sendable {
    case arKit = "ARKit (6DOF)"
    case coreMotion = "CoreMotion (3DOF)"
    case disabled = "Disabled"
}
