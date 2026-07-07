import Foundation
import Testing
import MotionStageClient
@testable import motionstage_ios

// MARK: - Wire-JSON builders
//
// `StateEventUpdate` / `SceneSnapshot` only expose Decodable inits, so tests
// construct inputs by decoding wire-format JSON (built via JSONSerialization to
// avoid manual escaping). This exercises the real decode + reduce path.

private enum Wire {
    static func decodeUpdate(_ object: [String: Any]) throws -> StateEventUpdate {
        let data = try JSONSerialization.data(withJSONObject: object)
        return try JSONDecoder().decode(StateEventUpdate.self, from: data)
    }

    static func eventUpdate(seq: Int, type: String, data: [String: Any]) -> [String: Any] {
        [
            "kind": "state_event",
            "seq": seq,
            "origin_session": NSNull(),
            "timestamp_ns": 0,
            "event": ["type": type, "data": data],
        ]
    }

    static func mode(_ dataFlow: String, _ recording: String) -> [String: Any] {
        ["data_flow": dataFlow, "recording": recording]
    }

    static func mapping(
        id: String,
        sourceDevice: String,
        sourceOutput: String = "motion.position",
        targetScene: String,
        targetObject: String,
        targetAttribute: String = "transform.translation",
        lock: Bool = false
    ) -> [String: Any] {
        [
            "mapping_id": id,
            "source_device": sourceDevice,
            "source_output": sourceOutput,
            "target_scene": targetScene,
            "target_object": targetObject,
            "target_attribute": targetAttribute,
            "component_mask": NSNull(),
            "lock": lock,
        ]
    }

    static func session(id: String, device: String, name: String = "iPhone", roles: [String] = ["MotionSource"], isHost: Bool = false) -> [String: Any] {
        [
            "session_id": id,
            "device_id": device,
            "device_name": name,
            "roles": roles,
            "is_host": isHost,
        ]
    }

    static func take(id: String, scene: String, name: String = "Take 1", frameCount: Int = 0, selected: Bool = false) -> [String: Any] {
        [
            "take_id": id,
            "scene_id": scene,
            "name": name,
            "path": "/takes/\(id)",
            "created_ns": 0,
            "frame_count": frameCount,
            "selected": selected,
            "deleted": false,
        ]
    }

    static func attribute(_ name: String) -> [String: Any] {
        [
            "name": name,
            "default_value": ["Vec3f": [0, 0, 0]],
            "current_value": ["Vec3f": [0, 0, 0]],
            "live_enabled": true,
            "record_enabled": true,
        ]
    }

    static func object(id: String, name: String, attributes: [String]) -> [String: Any] {
        [
            "object_id": id,
            "name": name,
            "attributes": attributes.map { attribute($0) },
        ]
    }

    static func scene(id: String, name: String, objects: [[String: Any]]) -> [String: Any] {
        ["scene_id": id, "name": name, "objects": objects]
    }

    static func snapshotUpdate(
        seq: Int,
        scenes: [[String: Any]] = [],
        mappings: [[String: Any]] = [],
        mode: [String: Any] = ["data_flow": "Idle", "recording": "Inactive"],
        activeScene: String? = nil,
        sessions: [[String: Any]] = [],
        takes: [[String: Any]] = []
    ) -> [String: Any] {
        var snapshot: [String: Any] = [
            "scenes": scenes,
            "mappings": mappings,
            "mode": mode,
            "active_scene": NSNull(),
            "sessions": sessions,
            "takes": takes,
            "playback": NSNull(),
            "seq": seq,
        ]
        if let activeScene {
            snapshot["active_scene"] = activeScene
        }
        return ["kind": "scene_snapshot", "snapshot": snapshot]
    }
}

private let deviceA = UUID().uuidString
private let deviceB = UUID().uuidString
private let sceneID = UUID().uuidString
private let objectID = UUID().uuidString

// MARK: - Snapshot fold

struct SnapshotFoldTests {
    @Test func snapshotPopulatesAllState() throws {
        let update = try Wire.decodeUpdate(Wire.snapshotUpdate(
            seq: 5,
            scenes: [Wire.scene(id: sceneID, name: "Main", objects: [
                Wire.object(id: objectID, name: "Cube", attributes: ["transform.translation", "transform.rotation"]),
            ])],
            mappings: [Wire.mapping(id: UUID().uuidString, sourceDevice: deviceA, targetScene: sceneID, targetObject: objectID)],
            mode: Wire.mode("Live", "Recording"),
            activeScene: sceneID,
            sessions: [Wire.session(id: UUID().uuidString, device: deviceA)],
            takes: [Wire.take(id: UUID().uuidString, scene: sceneID)]
        ))

        let state = SceneReducer.reduce(.empty, applying: update)

        #expect(state.seq == 5)
        #expect(state.scenes.count == 1)
        #expect(state.scenes.first?.objects.first?.attributes.count == 2)
        #expect(state.mappings.count == 1)
        #expect(state.sessions.count == 1)
        #expect(state.takes.count == 1)
        #expect(state.activeScene?.uuidString == sceneID)
        #expect(state.mode == RuntimeMode(dataFlow: .live, recording: .recording))
        // Recording is derived from the mode axis on a snapshot; take id unknown.
        #expect(state.recording.isRecording)
        #expect(state.recording.activeTakeID == nil)
    }

    @Test func staleSnapshotIsIgnored() throws {
        let fresh = try Wire.decodeUpdate(Wire.snapshotUpdate(seq: 10))
        let state = SceneReducer.reduce(.empty, applying: fresh)

        let stale = try Wire.decodeUpdate(Wire.snapshotUpdate(seq: 3, activeScene: sceneID))
        let after = SceneReducer.reduce(state, applying: stale)

        #expect(after == state) // unchanged
        #expect(after.activeScene == nil)
    }

    @Test func newerSnapshotReplacesState() throws {
        let first = try Wire.decodeUpdate(Wire.snapshotUpdate(seq: 2, activeScene: sceneID))
        var state = SceneReducer.reduce(.empty, applying: first)
        #expect(state.activeScene?.uuidString == sceneID)

        let second = try Wire.decodeUpdate(Wire.snapshotUpdate(seq: 7))
        state = SceneReducer.reduce(state, applying: second)
        #expect(state.seq == 7)
        #expect(state.activeScene == nil) // replaced wholesale
    }
}

// MARK: - Seq dedupe / ordering

struct SeqDedupeTests {
    @Test func eventAtOrBelowSnapshotSeqIsDiscarded() throws {
        let snapshot = try Wire.decodeUpdate(Wire.snapshotUpdate(seq: 5))
        let state = SceneReducer.reduce(.empty, applying: snapshot)

        // seq == snapshot.seq must be treated as already folded.
        let dup = try Wire.decodeUpdate(Wire.eventUpdate(
            seq: 5, type: "MappingCreated",
            data: ["mapping": Wire.mapping(id: UUID().uuidString, sourceDevice: deviceA, targetScene: sceneID, targetObject: objectID)]
        ))
        let afterDup = SceneReducer.reduce(state, applying: dup)
        #expect(afterDup.mappings.isEmpty)
        #expect(afterDup.seq == 5)

        // seq below is also discarded.
        let older = try Wire.decodeUpdate(Wire.eventUpdate(
            seq: 4, type: "MappingCreated",
            data: ["mapping": Wire.mapping(id: UUID().uuidString, sourceDevice: deviceA, targetScene: sceneID, targetObject: objectID)]
        ))
        #expect(SceneReducer.reduce(state, applying: older).mappings.isEmpty)
    }

    @Test func newerEventApplies() throws {
        let snapshot = try Wire.decodeUpdate(Wire.snapshotUpdate(seq: 5))
        let state = SceneReducer.reduce(.empty, applying: snapshot)
        let evt = try Wire.decodeUpdate(Wire.eventUpdate(
            seq: 6, type: "MappingCreated",
            data: ["mapping": Wire.mapping(id: UUID().uuidString, sourceDevice: deviceA, targetScene: sceneID, targetObject: objectID)]
        ))
        let after = SceneReducer.reduce(state, applying: evt)
        #expect(after.mappings.count == 1)
        #expect(after.seq == 6)
    }

    @Test func foldOrderingAcrossManyUpdates() throws {
        var state = SceneState.empty
        let mappingID = UUID().uuidString
        let updates: [[String: Any]] = [
            Wire.snapshotUpdate(seq: 1),
            Wire.eventUpdate(seq: 2, type: "MappingCreated", data: ["mapping": Wire.mapping(id: mappingID, sourceDevice: deviceA, targetScene: sceneID, targetObject: objectID)]),
            Wire.eventUpdate(seq: 3, type: "MappingLockChanged", data: ["mapping_id": mappingID, "lock": true]),
            Wire.eventUpdate(seq: 2, type: "MappingRemoved", data: ["mapping_id": mappingID]), // stale, ignored
            Wire.eventUpdate(seq: 4, type: "ModeChanged", data: ["mode": Wire.mode("Live", "Inactive")]),
        ]
        for object in updates {
            state = SceneReducer.reduce(state, applying: try Wire.decodeUpdate(object))
        }
        #expect(state.seq == 4)
        #expect(state.mappings.count == 1)
        #expect(state.mappings.first?.lock == true) // stale remove was dropped
        #expect(state.mode == .live)
    }
}

// MARK: - Baseline gating (pre-snapshot deltas)

struct BaselineGatingTests {
    @Test func preBaselineDeltaIsDroppedThenLowerSeqSnapshotFolds() throws {
        // A delta arriving before any snapshot must be dropped WITHOUT advancing
        // seq, so the authoritative seed snapshot (with a lower seq) still applies
        // and installs the baseline.
        let delta = try Wire.decodeUpdate(Wire.eventUpdate(
            seq: 5, type: "MappingCreated",
            data: ["mapping": Wire.mapping(id: UUID().uuidString, sourceDevice: deviceA, targetScene: sceneID, targetObject: objectID)]
        ))
        var state = SceneReducer.reduce(.empty, applying: delta)
        #expect(state == .empty)            // unchanged
        #expect(state.hasBaseline == false)
        #expect(state.seq == 0)             // seq NOT advanced by the dropped delta
        #expect(state.mappings.isEmpty)

        // Seed snapshot has a lower seq (2) than the dropped delta (5).
        let snapshot = try Wire.decodeUpdate(Wire.snapshotUpdate(
            seq: 2,
            scenes: [Wire.scene(id: sceneID, name: "Main", objects: [
                Wire.object(id: objectID, name: "Cube", attributes: ["transform.translation"]),
            ])],
            activeScene: sceneID
        ))
        state = SceneReducer.reduce(state, applying: snapshot)
        #expect(state.hasBaseline)
        #expect(state.seq == 2)             // snapshot folded despite lower seq
        #expect(state.scenes.count == 1)
        #expect(state.activeScene?.uuidString == sceneID)
    }

    @Test func firstSnapshotEstablishesBaselineRegardlessOfSeq() throws {
        // Even a seq-0 snapshot establishes the baseline from the empty state.
        let snapshot = try Wire.decodeUpdate(Wire.snapshotUpdate(seq: 0))
        let state = SceneReducer.reduce(.empty, applying: snapshot)
        #expect(state.hasBaseline)
        #expect(state.seq == 0)
    }

    @Test func postBaselineDeltaAppliesUnchanged() throws {
        // Behaviour after the baseline is unchanged: newer deltas apply.
        var state = SceneReducer.reduce(.empty, applying: try Wire.decodeUpdate(Wire.snapshotUpdate(seq: 1)))
        #expect(state.hasBaseline)

        let id = UUID().uuidString
        state = SceneReducer.reduce(state, applying: try Wire.decodeUpdate(Wire.eventUpdate(
            seq: 2, type: "MappingCreated",
            data: ["mapping": Wire.mapping(id: id, sourceDevice: deviceA, targetScene: sceneID, targetObject: objectID)]
        )))
        #expect(state.mappings.count == 1)
        #expect(state.seq == 2)
    }
}

// MARK: - Individual event application

struct EventApplicationTests {
    private func snapshotState(seq: Int = 0) throws -> SceneState {
        try SceneReducer.reduce(.empty, applying: Wire.decodeUpdate(Wire.snapshotUpdate(seq: seq)))
    }

    @Test func mappingLifecycle() throws {
        var state = try snapshotState()
        let id = UUID().uuidString
        state = SceneReducer.reduce(state, applying: try Wire.decodeUpdate(Wire.eventUpdate(
            seq: 1, type: "MappingCreated",
            data: ["mapping": Wire.mapping(id: id, sourceDevice: deviceA, targetScene: sceneID, targetObject: objectID)]
        )))
        #expect(state.mappings.count == 1)

        // Update replaces in place.
        state = SceneReducer.reduce(state, applying: try Wire.decodeUpdate(Wire.eventUpdate(
            seq: 2, type: "MappingUpdated",
            data: ["mapping": Wire.mapping(id: id, sourceDevice: deviceA, targetScene: sceneID, targetObject: objectID, targetAttribute: "transform.scale")]
        )))
        #expect(state.mappings.count == 1)
        #expect(state.mappings.first?.targetAttribute == "transform.scale")

        // Released removes.
        state = SceneReducer.reduce(state, applying: try Wire.decodeUpdate(Wire.eventUpdate(
            seq: 3, type: "MappingReleased", data: ["mapping_id": id, "reason": "lease lost"]
        )))
        #expect(state.mappings.isEmpty)
    }

    @Test func sessionRoster() throws {
        var state = try snapshotState()
        let sid = UUID().uuidString
        state = SceneReducer.reduce(state, applying: try Wire.decodeUpdate(Wire.eventUpdate(
            seq: 1, type: "SessionJoined",
            data: ["session_id": sid, "device_id": deviceB, "device_name": "iPad", "roles": ["CameraController"]]
        )))
        #expect(state.sessions.count == 1)
        #expect(state.sessions.first?.deviceName == "iPad")
        #expect(state.sessions.first?.roles == [.cameraController])

        state = SceneReducer.reduce(state, applying: try Wire.decodeUpdate(Wire.eventUpdate(
            seq: 2, type: "SessionLeft", data: ["session_id": sid, "reason": NSNull()]
        )))
        #expect(state.sessions.isEmpty)
    }

    @Test func recordingAndTakes() throws {
        var state = try snapshotState()
        let takeID = UUID().uuidString

        state = SceneReducer.reduce(state, applying: try Wire.decodeUpdate(Wire.eventUpdate(
            seq: 1, type: "RecordingStarted", data: ["take_id": takeID, "scene_id": sceneID]
        )))
        #expect(state.recording.isRecording)
        #expect(state.recording.activeTakeID?.uuidString == takeID)

        state = SceneReducer.reduce(state, applying: try Wire.decodeUpdate(Wire.eventUpdate(
            seq: 2, type: "TakeRegistered", data: ["take": Wire.take(id: takeID, scene: sceneID, frameCount: 300)]
        )))
        #expect(state.takes.count == 1)

        state = SceneReducer.reduce(state, applying: try Wire.decodeUpdate(Wire.eventUpdate(
            seq: 3, type: "RecordingStopped", data: ["take_id": takeID, "frame_count": 512]
        )))
        #expect(!state.recording.isRecording)
        #expect(state.recording.activeTakeID == nil)
        #expect(state.takes.first?.frameCount == 512)

        state = SceneReducer.reduce(state, applying: try Wire.decodeUpdate(Wire.eventUpdate(
            seq: 4, type: "TakeSelected", data: ["take_id": takeID, "scene_id": sceneID]
        )))
        #expect(state.takes.first?.selected == true)

        state = SceneReducer.reduce(state, applying: try Wire.decodeUpdate(Wire.eventUpdate(
            seq: 5, type: "TakeDeleted", data: ["take_id": takeID]
        )))
        #expect(state.takes.isEmpty)
    }

    @Test func modeChangedClearsRecordingWhenNotRecording() throws {
        var state = try snapshotState()
        let takeID = UUID().uuidString
        state = SceneReducer.reduce(state, applying: try Wire.decodeUpdate(Wire.eventUpdate(
            seq: 1, type: "RecordingStarted", data: ["take_id": takeID, "scene_id": sceneID]
        )))
        #expect(state.recording.isRecording)

        state = SceneReducer.reduce(state, applying: try Wire.decodeUpdate(Wire.eventUpdate(
            seq: 2, type: "ModeChanged", data: ["mode": Wire.mode("Live", "Inactive")]
        )))
        #expect(!state.recording.isRecording)
        #expect(state.mode == .live)
    }

    @Test func sceneActivatedAndLockChange() throws {
        var state = try snapshotState()
        let id = UUID().uuidString
        state = SceneReducer.reduce(state, applying: try Wire.decodeUpdate(Wire.eventUpdate(
            seq: 1, type: "SceneActivated", data: ["scene_id": sceneID]
        )))
        #expect(state.activeScene?.uuidString == sceneID)

        state = SceneReducer.reduce(state, applying: try Wire.decodeUpdate(Wire.eventUpdate(
            seq: 2, type: "MappingCreated",
            data: ["mapping": Wire.mapping(id: id, sourceDevice: deviceA, targetScene: sceneID, targetObject: objectID)]
        )))
        state = SceneReducer.reduce(state, applying: try Wire.decodeUpdate(Wire.eventUpdate(
            seq: 3, type: "MappingLockChanged", data: ["mapping_id": id, "lock": true]
        )))
        #expect(state.mappings.first?.lock == true)
    }

    @Test func unknownEventIsNoOp() throws {
        let state = try snapshotState(seq: 1)
        let after = SceneReducer.reduce(state, applying: try Wire.decodeUpdate(Wire.eventUpdate(
            seq: 2, type: "SomeFutureEvent", data: [:]
        )))
        #expect(after.seq == 2)
        #expect(after.mappings.isEmpty && after.sessions.isEmpty)
    }
}

// MARK: - Mode reconciliation

struct ModeReconcileTests {
    @Test func incomingModeIsAuthoritative() {
        let reconciled = SceneReducer.reconcileMode(
            current: .idle,
            incoming: RuntimeMode(dataFlow: .live, recording: .recording)
        )
        #expect(reconciled == RuntimeMode(dataFlow: .live, recording: .recording))
    }

    @Test func reconcileOverridesBothAxes() {
        let reconciled = SceneReducer.reconcileMode(current: .recording, incoming: .idle)
        #expect(reconciled == .idle)
    }
}

// MARK: - Mapping ownership

struct MappingOwnershipTests {
    @Test func ownDeviceIsThisDevice() {
        let dev = UUID()
        #expect(MappingOwner.resolve(sourceDevice: dev, myDeviceID: dev) == .thisDevice)
    }

    @Test func otherDeviceIsOther() {
        #expect(MappingOwner.resolve(sourceDevice: UUID(), myDeviceID: UUID()) == .otherDevice)
    }

    @Test func unknownLocalDeviceIsOther() {
        #expect(MappingOwner.resolve(sourceDevice: UUID(), myDeviceID: nil) == .otherDevice)
    }

    @Test func sceneStateOwnerHelper() throws {
        let dev = UUID()
        let mapping = MappingEntry(
            mappingID: UUID(), sourceDevice: dev, sourceOutput: "motion.position",
            targetScene: UUID(), targetObject: UUID(), targetAttribute: "x",
            componentMask: nil, lock: false
        )
        var state = SceneState.empty
        state.mappings = [mapping]
        #expect(state.owner(of: mapping, myDeviceID: dev) == .thisDevice)
        #expect(state.owner(of: mapping, myDeviceID: UUID()) == .otherDevice)
    }
}

// MARK: - Connection-event reducer

struct ConnectionEventReducerTests {
    @Test func firstConnectSetsSession() {
        let p = ConnectionEventReducer.reduce(
            .init(), event: .connected(sessionID: "abc123")
        )
        #expect(p.connection == .connected(sessionID: "abc123"))
        #expect(p.reconnect == .stable)
    }

    @Test func reconnectingThenConnectedKeepsOriginalSession() {
        var p = ConnectionEventReducer.Projection(connection: .connected(sessionID: "real"), reconnect: .stable)
        p = ConnectionEventReducer.reduce(p, event: .reconnecting(attempt: 2))
        #expect(p.reconnect == .reconnecting(attempt: 2))
        #expect(p.connection == .connected(sessionID: "real"))

        // Reconnect echo carries a placeholder id and must not clobber "real".
        p = ConnectionEventReducer.reduce(p, event: .connected(sessionID: "reconnected"))
        #expect(p.connection == .connected(sessionID: "real"))
        #expect(p.reconnect == .stable)
    }

    @Test func reconnectFailedSetsError() {
        var p = ConnectionEventReducer.Projection(connection: .connected(sessionID: "real"), reconnect: .reconnecting(attempt: 5))
        p = ConnectionEventReducer.reduce(p, event: .reconnectFailed(message: "gave up"))
        #expect(p.reconnect == .failed("gave up"))
        #expect(p.connection == .error("gave up"))
    }

    @Test func disconnectResets() {
        var p = ConnectionEventReducer.Projection(connection: .connected(sessionID: "real"), reconnect: .reconnecting(attempt: 1))
        p = ConnectionEventReducer.reduce(p, event: .disconnected)
        #expect(p.connection == .disconnected)
        #expect(p.reconnect == .stable)
    }

    @Test func errorEventSetsErrorConnection() {
        let p = ConnectionEventReducer.reduce(.init(), event: .error(.notConnected))
        if case .error = p.connection { } else { Issue.record("expected error connection state") }
    }

    @Test func sessionEstablishedReplacesStaleIDAfterReconnect() {
        // A reconnect echo keeps the old id (placeholder), but refreshing the
        // authoritative id from the client updates to the NEW server session.
        var p = ConnectionEventReducer.Projection(
            connection: .connected(sessionID: "old-session"),
            reconnect: .reconnecting(attempt: 1)
        )
        p = ConnectionEventReducer.reduce(p, event: .connected(sessionID: "reconnected"))
        #expect(p.connection == .connected(sessionID: "old-session")) // placeholder kept
        #expect(p.reconnect == .stable)

        p = ConnectionEventReducer.apply(sessionEstablished: "new-session", to: p)
        #expect(p.connection == .connected(sessionID: "new-session"))
        #expect(p.reconnect == .stable)
    }

    @Test func sessionEstablishedIgnoresPlaceholderIDs() {
        let base = ConnectionEventReducer.Projection(connection: .connected(sessionID: "real"), reconnect: .stable)
        #expect(ConnectionEventReducer.apply(sessionEstablished: "reconnected", to: base) == base)
        #expect(ConnectionEventReducer.apply(sessionEstablished: "unknown", to: base) == base)
        #expect(ConnectionEventReducer.apply(sessionEstablished: "", to: base) == base)
    }

    @Test func isRealSessionIDDetection() {
        #expect(ConnectionEventReducer.isRealSessionID("A1B2-real"))
        #expect(!ConnectionEventReducer.isRealSessionID("reconnected"))
        #expect(!ConnectionEventReducer.isRealSessionID("unknown"))
        #expect(!ConnectionEventReducer.isRealSessionID(""))
    }
}

// MARK: - Discovery helpers

struct DiscoveryHelperTests {
    @Test func ipv4AddressUnchanged() {
        #expect(DiscoveryService.formatSocketAddress(host: "192.168.1.10", port: "7788") == "192.168.1.10:7788")
    }

    @Test func ipv6AddressBracketed() {
        #expect(DiscoveryService.formatSocketAddress(host: "fe80::1", port: "7788") == "[fe80::1]:7788")
    }

    @Test func ipv6ScopeStripped() {
        #expect(DiscoveryService.formatSocketAddress(host: "fe80::1%en0", port: "7788") == "[fe80::1]:7788")
    }

    @Test func parseTXTNumericPort() {
        let parsed = DiscoveryService.parseTXTRecord(port: "4433", certFingerprint: "abcd")
        #expect(parsed.port == 4433)
        #expect(parsed.certFingerprint == "abcd")
    }

    @Test func parseTXTInvalidPortFallsBackToZero() {
        let parsed = DiscoveryService.parseTXTRecord(port: "not-a-port", certFingerprint: nil)
        #expect(parsed.port == 0)
        #expect(parsed.certFingerprint == nil)
    }

    @Test func parseTXTEmptyFingerprintIsNil() {
        let parsed = DiscoveryService.parseTXTRecord(port: nil, certFingerprint: "")
        #expect(parsed.port == 0)
        #expect(parsed.certFingerprint == nil)
    }
}
