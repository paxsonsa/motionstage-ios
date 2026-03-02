import ARKit
import CoreMotion
import Observation
import simd

@Observable
final class MotionTrackingService: @unchecked Sendable {
    var currentSample: MotionSample?
    var trackingMode: TrackingMode = .arKit

    private var arSession: ARSession?
    private var arDelegate: ARSessionDelegateAdapter?
    private let motionManager = CMMotionManager()
    private var previousPosition: SIMD3<Float> = .zero
    private var previousTimestamp: Double = 0
    private var originTransform: simd_float4x4 = matrix_identity_float4x4

    func start() {
        switch trackingMode {
        case .arKit:
            startARKit()
        case .coreMotion:
            startCoreMotion()
        case .disabled:
            stop()
        }
    }

    func stop() {
        arSession?.pause()
        arSession = nil
        arDelegate = nil

        motionManager.stopDeviceMotionUpdates()

        currentSample = nil
        previousPosition = .zero
        previousTimestamp = 0
    }

    func resetOrigin() {
        switch trackingMode {
        case .arKit:
            if let frame = arSession?.currentFrame {
                originTransform = frame.camera.transform
            }
        case .coreMotion:
            // CoreMotion attitude reference resets when we restart
            stop()
            start()
        case .disabled:
            break
        }
        previousPosition = .zero
        previousTimestamp = 0
    }

    // MARK: - ARKit

    private func startARKit() {
        motionManager.stopDeviceMotionUpdates()

        let session = ARSession()
        let delegate = ARSessionDelegateAdapter { [weak self] frame in
            self?.handleARFrame(frame)
        }
        session.delegate = delegate
        arSession = session
        arDelegate = delegate

        let config = ARWorldTrackingConfiguration()
        config.worldAlignment = .gravity
        session.run(config)
    }

    private func handleARFrame(_ frame: ARFrame) {
        let cameraTransform = frame.camera.transform
        let relativeTransform = originTransform.inverse * cameraTransform

        let position = SIMD3<Float>(
            relativeTransform.columns.3.x,
            relativeTransform.columns.3.y,
            relativeTransform.columns.3.z
        )

        let rotation = simd_quatf(relativeTransform)

        let now = frame.timestamp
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

        Task { @MainActor [weak self] in
            self?.currentSample = sample
        }
    }

    // MARK: - CoreMotion

    private func startCoreMotion() {
        arSession?.pause()
        arSession = nil
        arDelegate = nil

        guard motionManager.isDeviceMotionAvailable else { return }

        motionManager.deviceMotionUpdateInterval = 1.0 / 60.0
        motionManager.startDeviceMotionUpdates(
            using: .xArbitraryCorrectedZVertical,
            to: .main
        ) { [weak self] motion, _ in
            guard let self, let motion else { return }
            self.handleCoreMotion(motion)
        }
    }

    private func handleCoreMotion(_ motion: CMDeviceMotion) {
        let q = motion.attitude.quaternion
        var rotation = simd_quatf(
            ix: Float(q.x),
            iy: Float(q.y),
            iz: Float(q.z),
            r: Float(q.w)
        )
        
        // Transform rotation for landscape orientation
        // CoreMotion always reports in portrait, but the app is always in landscape
        // Apply a 90-degree counter-clockwise rotation around Z axis for landscape right
        let landscapeAdjustment = simd_quatf(angle: -.pi / 2, axis: [0, 0, 1])
        rotation = landscapeAdjustment * rotation

        // CoreMotion doesn't provide absolute position
        let position: SIMD3<Float> = .zero

        // CoreMotion provides no spatial velocity. userAcceleration is in g-units
        // (acceleration, not velocity) and would require double integration with
        // drift correction to be useful — not practical in this context.
        let velocity: SIMD3<Float> = .zero

        let sample = MotionSample(
            position: position,
            rotation: rotation,
            velocity: velocity,
            timestamp: motion.timestamp
        )

        currentSample = sample
    }
}

// MARK: - ARSessionDelegate adapter

private final class ARSessionDelegateAdapter: NSObject, ARSessionDelegate, @unchecked Sendable {
    let onFrame: @Sendable (ARFrame) -> Void

    init(onFrame: @escaping @Sendable (ARFrame) -> Void) {
        self.onFrame = onFrame
    }

    nonisolated func session(_ session: ARSession, didUpdate frame: ARFrame) {
        onFrame(frame)
    }
}
