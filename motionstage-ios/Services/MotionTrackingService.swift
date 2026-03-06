import ARKit
import Observation
import OSLog
import simd

@Observable
final class MotionTrackingService: @unchecked Sendable {
    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "com.motionstage.ios",
        category: "MotionTrackingService"
    )

    var currentSample: MotionSample?
    var trackingMode: TrackingMode = .arKit

    private var arSession: ARSession?
    private var arDelegate: ARSessionDelegateAdapter?
    private var previousPosition: SIMD3<Float> = .zero
    private var previousTimestamp: Double = 0
    private var originTransform: simd_float4x4 = matrix_identity_float4x4
    private var originInitialized = false
    private var lastCameraTransform: simd_float4x4?
    private var previousRotation: simd_quatf?

    deinit {
        stop()
    }

    func start() {
        switch trackingMode {
        case .arKit:
            startARKit()
        case .disabled:
            stop()
        }
    }

    func stop() {
        arSession?.pause()
        arSession = nil
        arDelegate = nil

        currentSample = nil
        previousPosition = .zero
        previousTimestamp = 0
        previousRotation = nil
        lastCameraTransform = nil
        originTransform = matrix_identity_float4x4
        originInitialized = false
    }

    func resetOrigin() {
        var didReset = false
        switch trackingMode {
        case .arKit:
            if arSession != nil {
                // Re-zero on the next incoming AR frame to avoid using a stale snapshot.
                originInitialized = false
                didReset = true
            } else if lastCameraTransform != nil {
                originInitialized = false
                didReset = true
            }
        case .disabled:
            break
        }
        previousPosition = .zero
        previousTimestamp = 0
        previousRotation = nil
        currentSample = .zero

        if didReset {
            Self.logger.info("Origin reset")
        } else {
            Self.logger.warning("Origin reset requested but no AR frame is available yet")
        }
    }

    // MARK: - ARKit

    private func startARKit() {
        guard arSession == nil else { return }

        let session = ARSession()
        let delegate = ARSessionDelegateAdapter { [weak self] cameraTransform, timestamp in
            self?.handleARFrame(cameraTransform: cameraTransform, timestamp: timestamp)
        }
        session.delegate = delegate
        arSession = session
        arDelegate = delegate
        originTransform = matrix_identity_float4x4
        originInitialized = false

        let config = ARWorldTrackingConfiguration()
        config.worldAlignment = .gravity
        session.run(config)
        Self.logger.info("ARKit tracking started")
    }

    private func handleARFrame(cameraTransform: simd_float4x4, timestamp: TimeInterval) {
        lastCameraTransform = cameraTransform
        if !originInitialized {
            originTransform = cameraTransform
            originInitialized = true
            previousPosition = .zero
            previousTimestamp = timestamp
            previousRotation = nil
            if Thread.isMainThread {
                currentSample = .zero
            } else {
                Task { @MainActor [weak self] in
                    self?.currentSample = .zero
                }
            }
            return
        }
        let relativeTransform = originTransform.inverse * cameraTransform

        // Convert ARKit (Y-up, right-handed) → Blender (Z-up, right-handed):
        //   Blender X =  ARKit X
        //   Blender Y = -ARKit Z  (ARKit backward = Blender -forward)
        //   Blender Z =  ARKit Y  (ARKit up = Blender up)
        let position = SIMD3<Float>(
            relativeTransform.columns.3.x,
            -relativeTransform.columns.3.z,
            relativeTransform.columns.3.y
        )

        let arkitRotation = simd_quatf(relativeTransform)
        let arkitToBlender = simd_quatf(angle: .pi / 2, axis: SIMD3<Float>(1, 0, 0))
        // Conjugate by Rz(180°) to reverse pitch and yaw directions while preserving
        // roll.  In the server's delta pipeline the arkitToBlender factor cancels out,
        // leaving the raw ARKit quaternion as the effective Blender delta; without this
        // flip, pitch and yaw arrive inverted in the Blender camera's local frame.
        let flipPitchYaw = simd_quatf(angle: .pi, axis: SIMD3<Float>(0, 0, 1))
        let correctedRotation = flipPitchYaw * arkitRotation * flipPitchYaw.inverse
        let mappedRotation = arkitToBlender * correctedRotation
        var rotation = simd_quatf(vector: simd_normalize(mappedRotation.vector))
        if let previousRotation, simd_dot(previousRotation.vector, rotation.vector) < 0 {
            // q and -q represent the same orientation; enforce continuity to avoid visible flips.
            rotation = simd_quatf(vector: -rotation.vector)
        }
        previousRotation = rotation

        let now = timestamp
        let dt = previousTimestamp > 0 ? Float(now - previousTimestamp) : 0
        let velocity: SIMD3<Float>
        if dt > 0 {
            velocity = (position - previousPosition) / dt
        } else {
            velocity = .zero
        }

        previousPosition = position
        previousTimestamp = now

        let sample = MotionSample(
            position: position,
            rotation: rotation,
            velocity: velocity,
            timestamp: now
        )

        if Thread.isMainThread {
            currentSample = sample
        } else {
            Task { @MainActor [weak self] in
                self?.currentSample = sample
            }
        }
    }
}

// MARK: - ARSessionDelegate adapter

private final class ARSessionDelegateAdapter: NSObject, ARSessionDelegate, @unchecked Sendable {
    let onFrame: @Sendable (simd_float4x4, TimeInterval) -> Void

    init(onFrame: @escaping @Sendable (simd_float4x4, TimeInterval) -> Void) {
        self.onFrame = onFrame
    }

    nonisolated func session(_ session: ARSession, didUpdate frame: ARFrame) {
        autoreleasepool {
            onFrame(frame.camera.transform, frame.timestamp)
        }
    }
}
