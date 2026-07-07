import Foundation
import MotionStageClient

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

/// Drives the HUD reconnecting indicator. Folded from the SDK's
/// `ConnectionEvent` stream (reconnect attempts were previously only logged).
enum ReconnectState: Equatable, Sendable {
    case stable
    case reconnecting(attempt: UInt32)
    case failed(String)

    var isReconnecting: Bool {
        if case .reconnecting = self { return true }
        return false
    }
}

/// Pure fold of `ConnectionEvent`s into the app's connection/reconnect UI
/// projection. Kept separate from the SDK subscription so it is unit-testable.
enum ConnectionEventReducer {
    struct Projection: Equatable, Sendable {
        var connection: ConnectionState
        var reconnect: ReconnectState

        init(connection: ConnectionState = .disconnected, reconnect: ReconnectState = .stable) {
            self.connection = connection
            self.reconnect = reconnect
        }
    }

    /// Session ids the SDK emits as placeholders rather than authoritative
    /// values: `ConnectionEvent.connected` carries `"reconnected"` on a
    /// reconnect echo, and async connect falls back to `"unknown"` when the id
    /// is not yet available. Neither should overwrite (or be surfaced as) a real
    /// server-assigned session id.
    static let placeholderSessionIDs: Set<String> = ["reconnected", "unknown"]

    /// Whether a session id is a real, server-assigned value (not a placeholder).
    static func isRealSessionID(_ id: String) -> Bool {
        !id.isEmpty && !placeholderSessionIDs.contains(id)
    }

    /// Fold a freshly-established, authoritative session id (read from the client
    /// after a (re)connection) into the projection. Pure: the impure read of
    /// `client.sessionID` lives in the service, which passes the value here so a
    /// reconnect that established a *new* server session replaces a stale id.
    static func apply(sessionEstablished sessionID: String, to projection: Projection) -> Projection {
        guard isRealSessionID(sessionID) else { return projection }
        var next = projection
        next.connection = .connected(sessionID: sessionID)
        next.reconnect = .stable
        return next
    }

    static func reduce(_ projection: Projection, event: ConnectionEvent) -> Projection {
        var next = projection
        switch event {
        case .connected(let sessionID):
            // A reconnect echo carries a placeholder session id; don't clobber a
            // real one we already hold. The service refreshes the authoritative
            // id from the client after the event (see `apply(sessionEstablished:)`).
            if case .connected = projection.connection {
                // keep existing session id
            } else {
                next.connection = .connected(sessionID: sessionID)
            }
            next.reconnect = .stable

        case .disconnected:
            next.connection = .disconnected
            next.reconnect = .stable

        case .reconnecting(let attempt):
            next.reconnect = .reconnecting(attempt: attempt)

        case .reconnectFailed(let message):
            next.reconnect = .failed(message)
            next.connection = .error(message)

        case .error(let error):
            next.connection = .error(error.localizedDescription)
        }
        return next
    }
}

enum TrackingMode: String, CaseIterable, Sendable {
    case arKit = "ARKit (6DOF)"
    case disabled = "Disabled"
}
