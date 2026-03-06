import Foundation
import QuartzCore
import MotionStageClient
import Observation

enum PositionUnitPreset: String, CaseIterable, Sendable {
    case centimeters = "Centimeters"
    case meters = "Meters"
    case millimeters = "Millimeters"

    var multiplier: Float {
        switch self {
        case .centimeters: 100.0
        case .meters: 1.0
        case .millimeters: 1000.0
        }
    }
}

@Observable
final class MotionPipeline {
    var isActive = false
    var timecodeSeconds: Double = 0

    private var displayLink: CADisplayLink?
    private var recordingStartTime: Double = 0

    private weak var trackingService: MotionTrackingService?
    private weak var motionStageService: MotionStageService?

    // Camera scalar defaults
    var focalLength: Float = 50.0
    var focusDistance: Float = 1.0
    var aperture: Float = 2.8

    // User-adjustable scale factor applied after the unit preset multiplier.
    var positionScaleFactor: Float = 1.0
    var positionUnitPreset: PositionUnitPreset = .meters

    var positionScale: Float {
        positionUnitPreset.multiplier * positionScaleFactor
    }

    func configure(tracking: MotionTrackingService, motionStage: MotionStageService) {
        trackingService = tracking
        motionStageService = motionStage
    }

    func start() {
        guard displayLink == nil else { return }

        isActive = true
        recordingStartTime = CACurrentMediaTime()

        let link = CADisplayLink(target: DisplayLinkTarget(pipeline: self), selector: #selector(DisplayLinkTarget.tick))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 120, preferred: 60)
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    func stop() {
        displayLink?.invalidate()
        displayLink = nil
        isActive = false
    }

    func resetTimecode() {
        recordingStartTime = CACurrentMediaTime()
        timecodeSeconds = 0
    }

    fileprivate func tick() {
        guard let trackingService, let motionStageService else { return }
        guard motionStageService.runtimeMode != .idle else { return }

        timecodeSeconds = CACurrentMediaTime() - recordingStartTime

        guard let sample = trackingService.currentSample else { return }

        let frame = CameraMotionFrame(
            position: sample.position * positionScale,
            rotation: sample.rotation,
            velocity: sample.velocity * positionScale,
            focalLength: focalLength,
            focusDistance: focusDistance,
            aperture: aperture,
            fieldMask: .all
        )

        motionStageService.sendMotionFrame(frame)
    }
}

// CADisplayLink requires an NSObject target
private final class DisplayLinkTarget: NSObject {
    weak var pipeline: MotionPipeline?

    init(pipeline: MotionPipeline) {
        self.pipeline = pipeline
    }

    @objc func tick() {
        pipeline?.tick()
    }
}
