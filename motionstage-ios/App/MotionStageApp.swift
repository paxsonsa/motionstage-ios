import SwiftUI

@main
struct MotionStageApp: App {
    @State private var motionStageService = MotionStageService()
    @State private var videoStreamingService = VideoStreamingService()
    @State private var discoveryService = DiscoveryService()
    @State private var trackingService = MotionTrackingService()
    @State private var pipeline = MotionPipeline()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(motionStageService)
                .environment(videoStreamingService)
                .environment(discoveryService)
                .environment(trackingService)
                .environment(pipeline)
                .preferredColorScheme(.dark)
                .onAppear {
                    pipeline.configure(tracking: trackingService, motionStage: motionStageService)
                    videoStreamingService.configure(motionStageService: motionStageService)
                    trackingService.start()
                }
        }
    }
}
