#if DEBUG
import MotionStageClient
import simd
import SwiftUI

// MARK: - Preview Harness

/// Wraps any view with all required environment services for Xcode previews.
/// Services are configured to the requested state before the first render.
///
/// Usage:
/// ```
/// #Preview("Live Mode") {
///     PreviewHarness(connection: .connected(sessionID: "abc"), mode: .live) {
///         RootView()
///     }
/// }
/// ```
struct PreviewHarness<Content: View>: View {
    @State private var motionStage: MotionStageService
    @State private var videoStreaming: VideoStreamingService
    @State private var discovery: DiscoveryService
    @State private var tracking: MotionTrackingService
    @State private var pipeline: MotionPipeline
    let content: Content

    init(
        connection: ConnectionState = .disconnected,
        mode: RuntimeMode = .idle,
        sample: MotionSample? = nil,
        timecode: Double = 0,
        focalLength: Float = 50,
        focusDistance: Float = 1.0,
        aperture: Float = 2.8,
        pipelineActive: Bool? = nil,
        videoState: VideoStreamState = .disabled,
        serverVideoAvailable: Bool = false,
        discoveredServers: [DiscoveredServer] = [],
        @ViewBuilder content: () -> Content
    ) {
        let ms = MotionStageService()
        ms.connectionState = connection
        ms.runtimeMode = mode

        let vs = VideoStreamingService()
        vs.state = videoState
        vs.serverVideoAvailable = serverVideoAvailable

        let ds = DiscoveryService()
        ds.servers = discoveredServers

        let ts = MotionTrackingService()
        ts.currentSample = sample

        let mp = MotionPipeline()
        mp.timecodeSeconds = timecode
        mp.focalLength = focalLength
        mp.focusDistance = focusDistance
        mp.aperture = aperture
        mp.isActive = pipelineActive ?? (mode == .live || mode == .recording)

        _motionStage = State(initialValue: ms)
        _videoStreaming = State(initialValue: vs)
        _discovery = State(initialValue: ds)
        _tracking = State(initialValue: ts)
        _pipeline = State(initialValue: mp)
        self.content = content()
    }

    var body: some View {
        content
            .environment(motionStage)
            .environment(videoStreaming)
            .environment(discovery)
            .environment(tracking)
            .environment(pipeline)
            .preferredColorScheme(.dark)
    }
}

// MARK: - Sample Data

enum PreviewData {
    /// Motion sample with active movement — position offset, rotation, velocity
    static let activeSample = MotionSample(
        position: SIMD3<Float>(0.42, 1.23, -0.56),
        rotation: simd_quatf(ix: 0.07, iy: -0.03, iz: 0.02, r: 0.997),
        velocity: SIMD3<Float>(0.12, 0.03, -0.08),
        timestamp: 0
    )

    /// Stationary sample — device at rest near origin
    static let stillSample = MotionSample(
        position: SIMD3<Float>(0.01, 0.02, -0.01),
        rotation: simd_quatf(ix: 0, iy: 0, iz: 0, r: 1),
        velocity: .zero,
        timestamp: 0
    )

    /// Discovered server list for connection previews
    static let sampleServers = [
        DiscoveredServer(id: "studio-mac", name: "Studio-Mac", host: "studio-mac.local", port: 4433, certFingerprint: "a1b2c3d4"),
        DiscoveredServer(id: "render-node", name: "Render-Node", host: "render-node.local", port: 4433, certFingerprint: "e5f6g7h8"),
    ]
}
#endif
