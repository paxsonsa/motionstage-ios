import SwiftUI

struct ResetButton: View {
    @Environment(MotionStageService.self) private var motionStageService
    @Environment(MotionPipeline.self) private var pipeline
    @Environment(MotionTrackingService.self) private var trackingService

    var body: some View {
        Button {
            pipeline.stop()
            pipeline.resetTimecode()
            motionStageService.resetScene()
            trackingService.resetOrigin()
        } label: {
            VStack(spacing: 3) {
                Image(systemName: "arrow.counterclockwise")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Color.msHUD)
                Text("RESET")
                    .font(.msControlLabel)
                    .foregroundStyle(Color.msHUDDim)
                    .tracking(0.5)
            }
            .frame(width: 44, height: 40)
            .background(
                RoundedRectangle(cornerRadius: 5)
                    .strokeBorder(Color.msGridLine, lineWidth: 1)
            )
        }
        .disabled(!motionStageService.isConnected)
        .opacity(motionStageService.isConnected ? 1 : 0.3)
    }
}

#if DEBUG
#Preview("Connected") {
    PreviewHarness(connection: .connected(sessionID: "preview")) {
        ResetButton()
            .padding(40)
            .background(Color.msSurface)
    }
}
#endif
