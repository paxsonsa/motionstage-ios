import Foundation
import MotionStageClient
import Observation
import OSLog
import UIKit

@Observable
final class MotionStageService {
    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "com.motionstage.ios",
        category: "MotionStageService"
    )

    var connectionState: ConnectionState = .disconnected
    var runtimeMode: RuntimeMode = .idle

    private var client: MotionStageClient?
    private var connectionEventsTask: Task<Void, Never>?
    private var consecutiveSendFailures = 0
    private static let maxConsecutiveSendFailures = 30

    var sessionID: String? {
        client?.sessionID
    }

    var isConnected: Bool {
        connectionState.isConnected
    }

    func connect(serverAddress: String, fingerprint: String? = nil, pairingToken: String? = nil) async {
        Self.logger.info(
            "Connect requested address=\(serverAddress, privacy: .public) pinnedFingerprint=\(fingerprint != nil) pairingToken=\(pairingToken != nil)"
        )
        connectionState = .connecting
        connectionEventsTask?.cancel()
        connectionEventsTask = nil

        // Capture device name on MainActor before hopping off
        let deviceName = UIDevice.current.name

        // Persist a stable device identity so reconnecting resumes the same session
        // instead of appearing as a new client. The FFI reads MOTIONSTAGE_DEVICE_ID.
        setenv("MOTIONSTAGE_DEVICE_ID", Self.persistentDeviceID(), 1)

        // Keep the screen awake while connected — ARKit/streaming shouldn't sleep.
        UIApplication.shared.isIdleTimerDisabled = true

        let result: Result<MotionStageClient, Error>
        do {
            let newClient = try MotionStageClient(
                deviceName: deviceName,
                outputAttributes: StandardAttributes.allKeys
            )
            if let fingerprint {
                try await newClient.connect(serverAddress: serverAddress, fingerprint: fingerprint, pairingToken: pairingToken)
            } else {
                try await newClient.connect(serverAddress: serverAddress, pairingToken: pairingToken)
            }
            result = .success(newClient)
        } catch {
            result = .failure(error)
        }

        switch result {
        case .success(let newClient):
            client = newClient
            connectionState = .connected(sessionID: newClient.sessionID ?? "unknown")
            consecutiveSendFailures = 0
            startConnectionEventLogging(for: newClient)
            Self.logger.info("Connect succeeded sessionID=\(newClient.sessionID ?? "unknown", privacy: .public)")
        case .failure(let error):
            connectionState = .error(error.localizedDescription)
            Self.logger.error(
                "Connect failed address=\(serverAddress, privacy: .public) error=\(error.localizedDescription, privacy: .public)"
            )
        }
    }

    func disconnect() {
        Self.logger.info("Disconnect requested")
        connectionEventsTask?.cancel()
        connectionEventsTask = nil
        client?.disconnect()
        client = nil
        connectionState = .disconnected
        runtimeMode = .idle
        consecutiveSendFailures = 0
        UIApplication.shared.isIdleTimerDisabled = false
        Self.logger.info("Disconnected")
    }

    /// A UUID persisted in UserDefaults so this device keeps a stable identity across
    /// app launches and reconnects (resumes its server session instead of duplicating).
    private static func persistentDeviceID() -> String {
        let key = "MotionStageDeviceID"
        let defaults = UserDefaults.standard
        if let existing = defaults.string(forKey: key), !existing.isEmpty {
            return existing
        }
        let id = UUID().uuidString.lowercased()
        defaults.set(id, forKey: key)
        return id
    }

    // MARK: - Video signaling bridge

    func createVideoOffer(
        streamID: String = "motionstage",
        trackID: String = "video"
    ) async throws -> VideoOffer {
        guard let client else { throw MotionStageError.notConnected }
        return try await client.createVideoOffer(streamID: streamID, trackID: trackID)
    }

    func sendVideoAnswer(_ sdp: String) async throws {
        guard let client else { throw MotionStageError.notConnected }
        try await client.sendVideoAnswer(sdp)
    }

    func sendVideoIce(candidate: String, sdpMid: String?, sdpMLineIndex: UInt16?) async throws {
        guard let client else { throw MotionStageError.notConnected }
        try await client.sendVideoIce(candidate: candidate, sdpMid: sdpMid, sdpMLineIndex: sdpMLineIndex)
    }

    func nextVideoSignal() throws -> VideoSignal? {
        guard let client else { throw MotionStageError.notConnected }
        return try client.nextVideoSignal()
    }

    func videoStreamStatus() async throws -> VideoStreamStatus {
        guard let client else { throw MotionStageError.notConnected }
        return try await client.videoStreamStatus()
    }

    func setMode(_ mode: RuntimeMode) {
        guard let client else {
            Self.logger.warning("Ignoring mode change: no active client")
            return
        }
        let previous = runtimeMode
        Self.logger.info(
            "Mode change requested requested=\(Self.describe(mode), privacy: .public) previous=\(Self.describe(previous), privacy: .public)"
        )
        runtimeMode = mode
        Task {
            do {
                var active = try await client.setDataFlow(mode.dataFlow)
                Self.logger.debug("setDataFlow response active=\(Self.describe(active), privacy: .public)")
                if active.recording != mode.recording {
                    active = try await client.setRecording(mode.recording)
                    Self.logger.debug("setRecording response active=\(Self.describe(active), privacy: .public)")
                }
                runtimeMode = active
                Self.logger.info("Mode change applied active=\(Self.describe(active), privacy: .public)")
            } catch {
                runtimeMode = previous
                connectionState = .error(error.localizedDescription)
                Self.logger.error(
                    "Mode change failed requested=\(Self.describe(mode), privacy: .public) previous=\(Self.describe(previous), privacy: .public) error=\(error.localizedDescription, privacy: .public)"
                )
            }
        }
    }

    func sendMotionFrame(_ frame: CameraMotionFrame) {
        guard let client else { return }
        do {
            try frame.send(via: client)
            if consecutiveSendFailures > 0 {
                Self.logger.info("Motion send recovered after \(self.consecutiveSendFailures) consecutive failures")
            }
            consecutiveSendFailures = 0
        } catch {
            consecutiveSendFailures += 1
            if consecutiveSendFailures == 1 || consecutiveSendFailures % 10 == 0 {
                Self.logger.warning(
                    "Motion send failed count=\(self.consecutiveSendFailures) error=\(error.localizedDescription, privacy: .public)"
                )
            }
            if consecutiveSendFailures >= Self.maxConsecutiveSendFailures {
                connectionState = .error("Send failed \(consecutiveSendFailures) consecutive times: \(error.localizedDescription)")
                Self.logger.error(
                    "Motion send failure threshold reached count=\(self.consecutiveSendFailures) error=\(error.localizedDescription, privacy: .public)"
                )
            }
        }
    }

    func sendFloat(attribute: String, value: Float) {
        guard let client else { return }
        do {
            try client.sendFloat(attribute: attribute, value: value)
        } catch {
            Self.logger.warning(
                "sendFloat failed attribute=\(attribute, privacy: .public) error=\(error.localizedDescription, privacy: .public)"
            )
        }
    }

    func resetScene() {
        guard let client else {
            Self.logger.warning("Ignoring reset scene: no active client")
            return
        }
        Self.logger.info("Reset scene requested")
        Task {
            do {
                try await client.setDataFlow(.idle)
                runtimeMode = .idle
                try await client.resetScene()
                Self.logger.info("Reset scene completed")
            } catch {
                connectionState = .error(error.localizedDescription)
                Self.logger.error("Reset scene failed error=\(error.localizedDescription, privacy: .public)")
            }
        }
    }

    private func startConnectionEventLogging(for client: MotionStageClient) {
        connectionEventsTask = Task {
            for await event in client.events {
                switch event {
                case .connected(let sessionID):
                    Self.logger.info("Connection event: connected sessionID=\(sessionID, privacy: .public)")
                case .disconnected:
                    Self.logger.warning("Connection event: disconnected")
                case .reconnecting(let attempt):
                    Self.logger.notice("Connection event: reconnecting attempt=\(attempt)")
                case .reconnectFailed(let message):
                    Self.logger.error("Connection event: reconnect failed message=\(message, privacy: .public)")
                case .error(let motionStageError):
                    Self.logger.error(
                        "Connection event: error message=\(motionStageError.localizedDescription, privacy: .public)"
                    )
                }
            }
        }
    }

    private static func describe(_ mode: RuntimeMode) -> String {
        "\(describe(mode.dataFlow))/\(describe(mode.recording))"
    }

    private static func describe(_ state: DataFlowState) -> String {
        switch state {
        case .idle: "idle"
        case .live: "live"
        }
    }

    private static func describe(_ state: RecordingState) -> String {
        switch state {
        case .inactive: "inactive"
        case .recording: "recording"
        case .playback: "playback"
        }
    }
}
