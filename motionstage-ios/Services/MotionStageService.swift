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

        let result: Result<MotionStageClient, Error>
        do {
            let newClient = try MotionStageClient(
                deviceName: deviceName,
                outputAttributes: StandardAttributes.all
            )
            try await newClient.connect(serverAddress: serverAddress, pairingToken: pairingToken)
            result = .success(newClient)
        } catch {
            result = .failure(error)
        }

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
        Task {
            do {
                let active = try await client.setMode(mode)
                runtimeMode = active
            } catch {
                connectionState = .error(error.localizedDescription)
            }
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
        Task {
            do {
                try await client.setMode(.idle)
                runtimeMode = .idle
                try await client.resetScene()
            } catch {
                connectionState = .error(error.localizedDescription)
            }
        }
    }
}
