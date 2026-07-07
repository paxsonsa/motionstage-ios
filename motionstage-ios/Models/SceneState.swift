import Foundation
import MotionStageClient

// MARK: - App-level projections of replicated server state
//
// These value types mirror the SDK's `SceneSnapshot` / `StateEvent` payloads
// but are fully constructible inside the app module (the SDK's summary structs
// only expose Decodable/`internal` inits). Keeping our own copies lets
// `SceneReducer` be a *pure* function over data we can build in unit tests,
// decoupled from the FFI subscription.

/// One attribute exposed by a scene object (a target-picker leaf).
struct SceneAttributeEntry: Equatable, Identifiable, Sendable {
    let name: String
    var id: String { name }

    init(name: String) {
        self.name = name
    }

    init(from attribute: SnapshotAttribute) {
        self.name = attribute.name
    }
}

/// A scene object and its attributes (a target-picker branch).
struct SceneObjectEntry: Equatable, Identifiable, Sendable {
    let objectID: UUID
    let name: String
    let attributes: [SceneAttributeEntry]
    var id: UUID { objectID }

    init(objectID: UUID, name: String, attributes: [SceneAttributeEntry]) {
        self.objectID = objectID
        self.name = name
        self.attributes = attributes
    }

    init(from object: SnapshotObject) {
        self.objectID = object.objectID
        self.name = object.name
        self.attributes = object.attributes.map(SceneAttributeEntry.init(from:))
    }
}

/// A scene (target-picker root).
struct SceneEntry: Equatable, Identifiable, Sendable {
    let sceneID: UUID
    var name: String
    var objects: [SceneObjectEntry]
    var id: UUID { sceneID }

    init(sceneID: UUID, name: String, objects: [SceneObjectEntry]) {
        self.sceneID = sceneID
        self.name = name
        self.objects = objects
    }

    init(from scene: SnapshotScene) {
        self.sceneID = scene.sceneID
        self.name = scene.name
        self.objects = scene.objects.map(SceneObjectEntry.init(from:))
    }
}

/// A live mapping (source output → target object/attribute).
struct MappingEntry: Equatable, Identifiable, Sendable {
    let mappingID: UUID
    let sourceDevice: UUID
    let sourceOutput: String
    let targetScene: UUID
    let targetObject: UUID
    let targetAttribute: String
    let componentMask: [Int]?
    var lock: Bool
    var id: UUID { mappingID }

    init(
        mappingID: UUID,
        sourceDevice: UUID,
        sourceOutput: String,
        targetScene: UUID,
        targetObject: UUID,
        targetAttribute: String,
        componentMask: [Int]?,
        lock: Bool
    ) {
        self.mappingID = mappingID
        self.sourceDevice = sourceDevice
        self.sourceOutput = sourceOutput
        self.targetScene = targetScene
        self.targetObject = targetObject
        self.targetAttribute = targetAttribute
        self.componentMask = componentMask
        self.lock = lock
    }

    init(from mapping: MappingSummary) {
        self.mappingID = mapping.mappingID
        self.sourceDevice = mapping.sourceDevice
        self.sourceOutput = mapping.sourceOutput
        self.targetScene = mapping.targetScene
        self.targetObject = mapping.targetObject
        self.targetAttribute = mapping.targetAttribute
        self.componentMask = mapping.componentMask
        self.lock = mapping.lock
    }
}

/// A registered take-catalog entry.
struct TakeEntry: Equatable, Identifiable, Sendable {
    let takeID: UUID
    let sceneID: UUID
    let name: String
    let path: String
    let createdNs: UInt64
    var frameCount: UInt64
    var selected: Bool
    var deleted: Bool
    var id: UUID { takeID }

    init(
        takeID: UUID,
        sceneID: UUID,
        name: String,
        path: String,
        createdNs: UInt64,
        frameCount: UInt64,
        selected: Bool,
        deleted: Bool
    ) {
        self.takeID = takeID
        self.sceneID = sceneID
        self.name = name
        self.path = path
        self.createdNs = createdNs
        self.frameCount = frameCount
        self.selected = selected
        self.deleted = deleted
    }

    init(from take: TakeInfo) {
        self.takeID = take.takeID
        self.sceneID = take.sceneID
        self.name = take.name
        self.path = take.path
        self.createdNs = take.createdNs
        self.frameCount = take.frameCount
        self.selected = take.selected
        self.deleted = take.deleted
    }
}

/// A session in the roster.
struct RosterMember: Equatable, Identifiable, Sendable {
    let sessionID: UUID
    let deviceID: UUID
    let deviceName: String
    let roles: [ClientRole]
    let isHost: Bool
    var id: UUID { sessionID }

    init(sessionID: UUID, deviceID: UUID, deviceName: String, roles: [ClientRole], isHost: Bool) {
        self.sessionID = sessionID
        self.deviceID = deviceID
        self.deviceName = deviceName
        self.roles = roles
        self.isHost = isHost
    }

    init(from session: SessionSummary) {
        self.sessionID = session.sessionID
        self.deviceID = session.deviceID
        self.deviceName = session.deviceName
        self.roles = session.roles
        self.isHost = session.isHost
    }
}

/// Transport playback status.
struct PlaybackInfo: Equatable, Sendable {
    let state: PlaybackState
    let takeID: UUID
    let playheadNs: UInt64
    let looping: Bool

    init(state: PlaybackState, takeID: UUID, playheadNs: UInt64, looping: Bool) {
        self.state = state
        self.takeID = takeID
        self.playheadNs = playheadNs
        self.looping = looping
    }

    init(from playback: PlaybackSummary) {
        self.state = playback.state
        self.takeID = playback.takeID
        self.playheadNs = playback.playheadNs
        self.looping = playback.looping
    }
}

/// Live recording status folded from Recording/Take events.
struct RecordingStatus: Equatable, Sendable {
    var isRecording: Bool
    var activeTakeID: UUID?

    init(isRecording: Bool = false, activeTakeID: UUID? = nil) {
        self.isRecording = isRecording
        self.activeTakeID = activeTakeID
    }
}

/// Whether a mapping's source is this device or another participant.
enum MappingOwner: Equatable, Sendable {
    case thisDevice
    case otherDevice

    /// Pure ownership derivation — a mapping is owned by this device when its
    /// resolved source device equals the local device id.
    static func resolve(sourceDevice: UUID, myDeviceID: UUID?) -> MappingOwner {
        if let myDeviceID, sourceDevice == myDeviceID { return .thisDevice }
        return .otherDevice
    }
}

// MARK: - SceneState

/// The full replicated-state projection held observably by `MotionStageService`.
/// Mutated exclusively through `SceneReducer` so the fold logic stays pure and
/// unit-testable.
struct SceneState: Equatable, Sendable {
    /// Highest event sequence folded in (or the seeding snapshot's `seq`).
    /// Events with `seq <= self.seq` are duplicates and discarded.
    var seq: UInt64 = 0
    /// Whether an authoritative snapshot has been folded yet. Until it is true,
    /// the state is the empty seq-0 placeholder and carries no server baseline;
    /// delta events that arrive before the first snapshot are dropped rather than
    /// applied (see `SceneReducer`).
    var hasBaseline: Bool = false
    var scenes: [SceneEntry] = []
    var activeScene: UUID?
    var sessions: [RosterMember] = []
    var mappings: [MappingEntry] = []
    var takes: [TakeEntry] = []
    var mode: RuntimeMode = .idle
    var playback: PlaybackInfo?
    var recording: RecordingStatus = RecordingStatus()

    static let empty = SceneState()

    /// The active scene (or the first known scene) used to drive target pickers.
    var activeSceneEntry: SceneEntry? {
        if let activeScene, let match = scenes.first(where: { $0.sceneID == activeScene }) {
            return match
        }
        return scenes.first
    }

    /// Human-readable object name for a target object id, searching all scenes.
    func objectName(_ id: UUID) -> String? {
        for scene in scenes {
            if let object = scene.objects.first(where: { $0.objectID == id }) {
                return object.name
            }
        }
        return nil
    }

    /// Ownership of a mapping relative to the local device.
    func owner(of mapping: MappingEntry, myDeviceID: UUID?) -> MappingOwner {
        MappingOwner.resolve(sourceDevice: mapping.sourceDevice, myDeviceID: myDeviceID)
    }
}

// MARK: - SceneReducer (pure)

/// Pure fold of the SDK's `StateEventUpdate` stream into `SceneState`.
///
/// - Snapshots are authoritative full-world resyncs: they replace state when
///   their `seq` is at least the current `seq`, or whenever no baseline has been
///   folded yet (a stale snapshot after a baseline is ignored so it can't
///   clobber newer applied events; a pre-baseline snapshot always applies).
/// - Events are applied only when strictly newer than the current `seq`
///   (`seq <= state.seq` are already folded into a prior snapshot/event and are
///   discarded — the dedupe rule).
/// - Pre-baseline deltas are dropped without advancing `seq`. Before the first
///   snapshot, the state is the empty seq-0 placeholder; applying a delta there
///   would advance `seq` and then cause the authoritative seed snapshot (which
///   has a lower `seq`) to be discarded, leaving state without its baseline. The
///   wire guarantees the handshake snapshot precedes the session's deltas, and
///   the explicit seed snapshot covers the join race, so any delta arriving
///   before a baseline is one the forthcoming snapshot already folds in — safe
///   to drop.
enum SceneReducer {
    static func reduce(_ state: SceneState, applying update: StateEventUpdate) -> SceneState {
        switch update {
        case .snapshot(let snapshot):
            return apply(snapshot: snapshot, to: state)
        case .event(let envelope):
            return apply(envelope: envelope, to: state)
        }
    }

    // MARK: Snapshot fold

    static func apply(snapshot: SceneSnapshot, to state: SceneState) -> SceneState {
        // Apply if it advances (or matches) the folded sequence, or if we have no
        // baseline yet (the pre-baseline seq-0 placeholder must accept the first
        // snapshot regardless of seq).
        guard snapshot.seq >= state.seq || !state.hasBaseline else { return state }

        var next = SceneState()
        next.seq = snapshot.seq
        next.hasBaseline = true
        next.scenes = snapshot.scenes.map(SceneEntry.init(from:))
        next.activeScene = snapshot.activeScene
        next.sessions = snapshot.sessions.map(RosterMember.init(from:))
        next.mappings = snapshot.mappings.map(MappingEntry.init(from:))
        next.takes = snapshot.takes.map(TakeEntry.init(from:))
        next.mode = snapshot.mode
        next.playback = snapshot.playback.map(PlaybackInfo.init(from:))
        // A snapshot conveys whether recording is live via the mode axis, but
        // not which take is being recorded (that only arrives on a
        // RecordingStarted event), so the active take id stays unknown.
        next.recording = RecordingStatus(
            isRecording: snapshot.mode.recording == .recording,
            activeTakeID: nil
        )
        return next
    }

    // MARK: Event fold

    static func apply(envelope: StateEventEnvelope, to state: SceneState) -> SceneState {
        // Drop deltas that arrive before the first authoritative snapshot: there
        // is no baseline to mutate, and advancing `seq` here would cause the
        // lower-seq seed snapshot to be discarded. `seq` is left untouched so the
        // snapshot still applies (see the reducer doc comment).
        guard state.hasBaseline else { return state }
        // Dedupe: only strictly-newer events mutate state.
        guard envelope.seq > state.seq else { return state }
        var next = state
        next.seq = envelope.seq
        apply(event: envelope.event, to: &next)
        return next
    }

    /// Reconcile the two-axis runtime mode: the server-sent mode is
    /// authoritative on both `dataFlow` and `recording`.
    static func reconcileMode(current: RuntimeMode, incoming: RuntimeMode) -> RuntimeMode {
        incoming
    }

    private static func apply(event: StateEvent, to state: inout SceneState) {
        switch event {
        case .modeChanged(let mode):
            state.mode = reconcileMode(current: state.mode, incoming: mode)
            // If the server says we are no longer recording, clear live status.
            if mode.recording != .recording, state.recording.isRecording {
                state.recording = RecordingStatus(isRecording: false, activeTakeID: nil)
            }

        case .sceneLoaded(let sceneID, let name):
            if let index = state.scenes.firstIndex(where: { $0.sceneID == sceneID }) {
                state.scenes[index].name = name
            } else {
                state.scenes.append(SceneEntry(sceneID: sceneID, name: name, objects: []))
            }

        case .sceneActivated(let sceneID):
            state.activeScene = sceneID

        case .mappingCreated(let mapping), .mappingUpdated(let mapping):
            upsertMapping(MappingEntry(from: mapping), in: &state)

        case .mappingRemoved(let mappingID), .mappingReleased(let mappingID, _):
            state.mappings.removeAll { $0.mappingID == mappingID }

        case .mappingLockChanged(let mappingID, let lock):
            if let index = state.mappings.firstIndex(where: { $0.mappingID == mappingID }) {
                state.mappings[index].lock = lock
            }

        case .sessionJoined(let sessionID, let deviceID, let deviceName, let roles):
            let member = RosterMember(
                sessionID: sessionID,
                deviceID: deviceID,
                deviceName: deviceName,
                roles: roles,
                isHost: false
            )
            if let index = state.sessions.firstIndex(where: { $0.sessionID == sessionID }) {
                state.sessions[index] = member
            } else {
                state.sessions.append(member)
            }

        case .sessionLeft(let sessionID, _):
            state.sessions.removeAll { $0.sessionID == sessionID }

        case .recordingStarted(let takeID, _):
            state.recording = RecordingStatus(isRecording: true, activeTakeID: takeID)

        case .recordingStopped(let takeID, let frameCount):
            state.recording = RecordingStatus(isRecording: false, activeTakeID: nil)
            if let index = state.takes.firstIndex(where: { $0.takeID == takeID }) {
                state.takes[index].frameCount = frameCount
            }

        case .takeRegistered(let take):
            let entry = TakeEntry(from: take)
            if let index = state.takes.firstIndex(where: { $0.takeID == entry.takeID }) {
                state.takes[index] = entry
            } else {
                state.takes.append(entry)
            }

        case .takeSelected(let takeID, _):
            for index in state.takes.indices {
                state.takes[index].selected = (state.takes[index].takeID == takeID)
            }

        case .takeDeleted(let takeID):
            state.takes.removeAll { $0.takeID == takeID }

        case .playbackChanged(let playbackState, let takeID, let playheadNs, let looping):
            state.playback = PlaybackInfo(
                state: playbackState,
                takeID: takeID,
                playheadNs: playheadNs,
                looping: looping
            )

        case .baselineApplied:
            break

        case .unknown:
            break
        }
    }

    private static func upsertMapping(_ mapping: MappingEntry, in state: inout SceneState) {
        if let index = state.mappings.firstIndex(where: { $0.mappingID == mapping.mappingID }) {
            state.mappings[index] = mapping
        } else {
            state.mappings.append(mapping)
        }
    }
}
