import MotionStageClient
import SwiftUI

struct LiveButton: View {
    @Environment(MotionStageService.self) private var motionStageService
    @Environment(MotionPipeline.self) private var pipeline
    @Environment(MotionTrackingService.self) private var trackingService

    private var isLive: Bool {
        motionStageService.runtimeMode == .live
    }

    var body: some View {
        Button {
            if isLive {
                motionStageService.setMode(.idle)
                pipeline.stop()
            } else {
                trackingService.start()
                // Re-zero at Live start to avoid inheriting stale AR orientation/position drift.
                trackingService.resetOrigin()
                pipeline.resetTimecode()
                pipeline.start()
                motionStageService.setMode(.live)
            }
        } label: {
            Text("LIVE")
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(isLive ? .white : Color.msHUD)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 4)
                        .fill(isLive ? Color.msLive : Color.clear)
                        .overlay(
                            RoundedRectangle(cornerRadius: 4)
                                .strokeBorder(isLive ? Color.msLive : Color.msHUD.opacity(0.4), lineWidth: 1)
                        )
                )
        }
        .disabled(!motionStageService.isConnected)
        .opacity(motionStageService.isConnected ? 1 : 0.3)
    }
}
