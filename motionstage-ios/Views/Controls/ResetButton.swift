import SwiftUI

struct ResetButton: View {
    @Environment(MotionStageService.self) private var motionStageService
    @Environment(MotionPipeline.self) private var pipeline
    @Environment(MotionTrackingService.self) private var trackingService

    var body: some View {
        Button {
            // Full reset sequence
            pipeline.stop()
            pipeline.resetTimecode()
            motionStageService.resetScene()
            trackingService.resetOrigin()
        } label: {
            Image(systemName: "arrow.counterclockwise")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(Color.msHUD)
                .frame(width: 36, height: 36)
                .background(
                    RoundedRectangle(cornerRadius: 4)
                        .strokeBorder(Color.msHUD.opacity(0.4), lineWidth: 1)
                )
        }
        .disabled(!motionStageService.isConnected)
        .opacity(motionStageService.isConnected ? 1 : 0.3)
    }
}
