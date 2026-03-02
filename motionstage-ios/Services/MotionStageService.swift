import Foundation
import MotionStageClient
import Observation
import UIKit

@Observable
final class MotionStageService {
    var connectionState: ConnectionState = .disconnected
    var runtimeMode: RuntimeMode = .idle

    private var client: MotionStageClient?
    private var consecutiveSendFailures = 0
    private static let maxConsecutiveSendFailures = 30

    var sessionID: String? {
        client?.sessionID
    }

    var isConnected: Bool {
        connectionState.isConnected
    }

    func connect(serverAddress: String, pairingToken: String? = nil) async {
        connectionState = .connecting

        // Capture device name on MainActor before hopping off
        let deviceName = UIDevice.current.name

        // Run the blocking FFI calls on a detached task to avoid freezing the main thread.
        // MotionStageClient.connect() calls runtime.block_on() internally for the QUIC handshake.
        let result = await Task.detached(priority: .userInitiated) {
            do {
                let newClient = try MotionStageClient(
                    deviceName: deviceName,
                    outputAttributes: StandardAttributes.all
                )
                try newClient.connect(serverAddress: serverAddress, pairingToken: pairingToken)
                return Result<MotionStageClient, Error>.success(newClient)
            } catch {
                return Result<MotionStageClient, Error>.failure(error)
            }
        }.value

        switch result {
        case .success(let newClient):
            client = newClient
            connectionState = .connected(sessionID: newClient.sessionID ?? "unknown")
        case .failure(let error):
            connectionState = .error(error.localizedDescription)
        }
    }

    func disconnect() {
        client?.disconnect()
        client = nil
        connectionState = .disconnected
        runtimeMode = .idle
    }

    func setMode(_ mode: RuntimeMode) {
        guard let client else { return }
        do {
            let active = try client.setMode(mode)
            runtimeMode = active
        } catch {
            connectionState = .error(error.localizedDescription)
        }
    }

    func sendMotionFrame(_ frame: MotionFrame) {
        guard client != nil else { return }
        do {
            try client?.sendMotionFrame(frame)
            consecutiveSendFailures = 0
        } catch {
            consecutiveSendFailures += 1
            if consecutiveSendFailures >= Self.maxConsecutiveSendFailures {
                connectionState = .error("Send failed \(consecutiveSendFailures) consecutive times: \(error.localizedDescription)")
            }
        }
    }

    func sendFloat(attribute: String, value: Float) {
        guard let client else { return }
        try? client.sendFloat(attribute: attribute, value: value)
    }

    func resetScene() {
        guard let client else { return }
        do {
            try client.setMode(.idle)
            runtimeMode = .idle
            try client.resetScene()
        } catch {
            connectionState = .error(error.localizedDescription)
        }
    }
}
