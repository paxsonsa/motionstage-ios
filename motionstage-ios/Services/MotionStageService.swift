import Foundation
import MotionStageClient
import Observation
import OSLog
import UIKit

@MainActor
@Observable
final class MotionStageService {
    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "com.motionstage.ios",
        category: "MotionStageService"
    )

    var connectionState: ConnectionState = .disconnected
    var runtimeMode: RuntimeMode = .idle

    /// HUD reconnecting indicator, folded from the SDK connection-event stream.
    var reconnect: ReconnectState = .stable

    /// Replicated server state (sessions, mappings, mode, takes, scenes),
    /// folded from the SDK state-event stream via `SceneReducer`.
    var sceneState: SceneState = .empty

    private var client: MotionStageClient?
    private var connectionEventsTask: Task<Void, Never>?
    private var stateEventsTask: Task<Void, Never>?
    private var seedSnapshotTask: Task<Void, Never>?

    /// Monotonically incremented on every `connect()` and `disconnect()`. Late
    /// async work captured against a given generation (e.g. a seed snapshot
    /// fetched from a client that has since been superseded or disconnected)
    /// compares this before mutating state, so a stale result cannot fold into
    /// the current session.
    private var connectGeneration = 0

    /// Thread-safe conduit for the per-frame CADisplayLink send path. Owns the
    /// active client handle and the consecutive-failure counter behind a lock so
    /// the `nonisolated` `sendMotionFrame` never touches this actor's observable
    /// state (see `sendMotionFrame`).
    private let sendChannel = MotionSendChannel()

    var sessionID: String? {
        client?.sessionID
    }

    /// Local device id (used to derive mapping ownership and default the
    /// source device of newly-created own-device mappings).
    var deviceUUID: UUID? {
        client?.deviceID.flatMap { UUID(uuidString: $0) }
    }

    var isConnected: Bool {
        connectionState.isConnected
    }

    func connect(serverAddress: String, fingerprint: String? = nil, pairingToken: String? = nil) async {
        Self.logger.info(
            "Connect requested address=\(serverAddress, privacy: .public) pinnedFingerprint=\(fingerprint != nil) pairingToken=\(pairingToken != nil)"
        )
        connectionState = .connecting
        reconnect = .stable
        sceneState = .empty
        // Supersede any prior connection: bump the generation so in-flight async
        // work from a previous client can detect it is stale, and tear down its
        // streams / seed task and the per-frame send channel.
        connectGeneration &+= 1
        connectionEventsTask?.cancel()
        connectionEventsTask = nil
        stateEventsTask?.cancel()
        stateEventsTask = nil
        seedSnapshotTask?.cancel()
        seedSnapshotTask = nil
        sendChannel.deactivate()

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
            sendChannel.activate(newClient)
            connectionState = .connected(sessionID: newClient.sessionID ?? "unknown")
            reconnect = .stable
            startConnectionEventStream(for: newClient)
            startStateEventStream(for: newClient)
            seedSceneSnapshot(from: newClient)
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
        // Bump the generation so any in-flight seed snapshot from this client is
        // dropped rather than folded after we tear down.
        connectGeneration &+= 1
        connectionEventsTask?.cancel()
        connectionEventsTask = nil
        stateEventsTask?.cancel()
        stateEventsTask = nil
        seedSnapshotTask?.cancel()
        seedSnapshotTask = nil
        sendChannel.deactivate()
        client?.disconnect()
        client = nil
        connectionState = .disconnected
        runtimeMode = .idle
        reconnect = .stable
        sceneState = .empty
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

    /// Send a single motion frame. Deliberately `nonisolated`: this is driven by
    /// the CADisplayLink callback at up to 120 Hz, so it must run inline without
    /// hopping to the main actor per frame. It touches only the Sendable
    /// `MotionSendChannel` (which owns the client handle and failure counter
    /// behind a lock) — never this actor's observable properties — and hops to
    /// the main actor only to surface a terminal, repeated-failure condition
    /// into `connectionState`.
    nonisolated func sendMotionFrame(_ frame: CameraMotionFrame) {
        switch sendChannel.send(frame, logger: Self.logger) {
        case .ok, .noClient, .failed:
            break
        case .thresholdReached(let message):
            Task { @MainActor [weak self] in
                self?.connectionState = .error(message)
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

    // MARK: - Operator-plane mapping ops

    /// Create a mapping sourced from this device's own output. The confirming
    /// `MappingCreated` event (folded via `SceneReducer`) is what updates the
    /// observable mapping list — callers should treat the returned summary as
    /// the server-confirmed result, and surface a thrown
    /// `MotionStageError.operationRejected` to the user.
    @discardableResult
    func createMapping(
        sourceOutput: String,
        targetObject: UUID,
        targetAttribute: String,
        componentMask: [Int]? = nil
    ) async throws -> MappingSummary {
        guard let client else { throw MotionStageError.notConnected }
        return try await client.createMapping(
            sourceOutput: sourceOutput,
            targetObject: targetObject,
            targetAttribute: targetAttribute,
            componentMask: componentMask
        )
    }

    /// Remove a mapping (own source device only for non-operator sessions).
    func removeMapping(_ mappingID: UUID) async throws {
        guard let client else { throw MotionStageError.notConnected }
        try await client.removeMapping(mappingID: mappingID)
    }

    // MARK: - Event streams

    /// Fold the SDK connection-event stream into `connectionState` + the HUD
    /// `reconnect` indicator via the pure `ConnectionEventReducer`.
    private func startConnectionEventStream(for client: MotionStageClient) {
        connectionEventsTask = Task { [weak self] in
            for await event in client.events {
                guard let self else { return }
                self.applyConnectionEvent(event)
            }
        }
    }

    @MainActor
    private func applyConnectionEvent(_ event: ConnectionEvent) {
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

        var projection = ConnectionEventReducer.reduce(
            ConnectionEventReducer.Projection(connection: connectionState, reconnect: reconnect),
            event: event
        )
        // The SDK conveys only a placeholder session id on a reconnect echo
        // (`ConnectionEvent.connected(sessionID: "reconnected")`), so the reducer
        // deliberately keeps the id it already holds. When a (re)connection
        // completes, refresh the authoritative id from the client: a reconnect
        // that established a *new* server session updates `connectionState`
        // instead of keeping the stale id forever.
        if case .connected = event,
           let realID = client?.sessionID,
           ConnectionEventReducer.isRealSessionID(realID) {
            projection = ConnectionEventReducer.apply(sessionEstablished: realID, to: projection)
        }
        connectionState = projection.connection
        reconnect = projection.reconnect
    }

    /// Fold the SDK state-event stream (snapshots + deltas) into `sceneState`
    /// via the pure `SceneReducer`, reconciling the two-axis runtime mode into
    /// the HUD's `runtimeMode` when it changes authoritatively.
    private func startStateEventStream(for client: MotionStageClient) {
        stateEventsTask = Task { [weak self] in
            for await update in client.stateEvents {
                guard let self else { return }
                self.applyStateUpdate(update)
            }
        }
    }

    /// Fetch and fold an explicit initial snapshot so target pickers/rosters
    /// populate immediately, without waiting for the next unsolicited snapshot.
    private func seedSceneSnapshot(from client: MotionStageClient) {
        // Capture the generation this fetch belongs to so a snapshot that arrives
        // after the service has moved on (reconnected/disconnected/superseded)
        // cannot fold into the current — unrelated — `sceneState`.
        let generation = connectGeneration
        seedSnapshotTask = Task { [weak self] in
            guard let self else { return }
            do {
                let snapshot = try await client.sceneSnapshot()
                // Drop the snapshot unless it still belongs to the live client of
                // the same connect generation it was fetched under.
                guard self.connectGeneration == generation, self.client === client else {
                    Self.logger.debug("Dropping stale seed snapshot (superseded client/generation)")
                    return
                }
                self.applyStateUpdate(.snapshot(snapshot))
            } catch {
                Self.logger.debug(
                    "Initial scene snapshot fetch failed error=\(error.localizedDescription, privacy: .public)"
                )
            }
        }
    }

    @MainActor
    private func applyStateUpdate(_ update: StateEventUpdate) {
        let previous = sceneState
        let next = SceneReducer.reduce(previous, applying: update)
        sceneState = next
        // Reconcile the authoritative two-axis mode into the HUD state.
        if next.mode != previous.mode {
            runtimeMode = next.mode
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

// MARK: - MotionSendChannel

/// Thread-safe conduit backing `MotionStageService.sendMotionFrame`.
///
/// `MotionStageService` is `@MainActor`, but motion frames are produced on the
/// CADisplayLink callback at up to 120 Hz and the per-frame send must not hop to
/// the main actor. This box holds the active client handle and the
/// consecutive-failure counter behind a lock so the service's `nonisolated`
/// send path touches only Sendable state — never the observable properties.
/// The FFI send itself runs outside the lock (the client is `@unchecked
/// Sendable` and its send path is internally synchronised); the local binding
/// keeps the client alive for the duration of the call.
private final class MotionSendChannel: @unchecked Sendable {
    enum Outcome: Sendable {
        case ok
        case noClient
        case failed
        /// Repeated failures crossed the threshold; carries the message to fold
        /// into `connectionState` on the main actor.
        case thresholdReached(String)
    }

    private static let maxConsecutiveFailures = 30

    private let lock = NSLock()
    private var client: MotionStageClient?
    private var consecutiveFailures = 0

    func activate(_ client: MotionStageClient) {
        lock.lock()
        self.client = client
        consecutiveFailures = 0
        lock.unlock()
    }

    func deactivate() {
        lock.lock()
        client = nil
        consecutiveFailures = 0
        lock.unlock()
    }

    func send(_ frame: CameraMotionFrame, logger: Logger) -> Outcome {
        lock.lock()
        let client = self.client
        lock.unlock()
        guard let client else { return .noClient }

        do {
            try frame.send(via: client)
            lock.lock()
            let recovered = consecutiveFailures
            consecutiveFailures = 0
            lock.unlock()
            if recovered > 0 {
                logger.info("Motion send recovered after \(recovered) consecutive failures")
            }
            return .ok
        } catch {
            lock.lock()
            consecutiveFailures += 1
            let count = consecutiveFailures
            lock.unlock()
            if count == 1 || count % 10 == 0 {
                logger.warning(
                    "Motion send failed count=\(count) error=\(error.localizedDescription, privacy: .public)"
                )
            }
            if count >= Self.maxConsecutiveFailures {
                logger.error(
                    "Motion send failure threshold reached count=\(count) error=\(error.localizedDescription, privacy: .public)"
                )
                return .thresholdReached(
                    "Send failed \(count) consecutive times: \(error.localizedDescription)"
                )
            }
            return .failed
        }
    }
}
