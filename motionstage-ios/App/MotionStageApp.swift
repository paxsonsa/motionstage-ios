import SwiftUI

@main
struct MotionStageApp: App {
    @State private var motionStageService = MotionStageService()
    @State private var discoveryService = DiscoveryService()
    @State private var trackingService = MotionTrackingService()
    @State private var pipeline = MotionPipeline()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(motionStageService)
                .environment(discoveryService)
                .environment(trackingService)
                .environment(pipeline)
                .preferredColorScheme(.dark)
                .onAppear {
                    pipeline.configure(tracking: trackingService, motionStage: motionStageService)
                    trackingService.trackingMode = .coreMotion
                    trackingService.start()
                }
        }
    }
}
