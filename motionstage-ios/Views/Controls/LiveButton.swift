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
                trackingService.resetOrigin()
                pipeline.resetTimecode()
                pipeline.start()
                motionStageService.setMode(.live)
            }
        } label: {
            VStack(spacing: 3) {
                Image(systemName: isLive ? "dot.radiowaves.left.and.right" : "wave.3.right")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(isLive ? .white : Color.msHUD)
                Text("LIVE")
                    .font(.msControlLabel)
                    .foregroundStyle(isLive ? .white : Color.msHUDDim)
                    .tracking(0.5)
            }
            .frame(width: 52, height: 42)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(isLive ? Color.msLive : Color.clear)
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .strokeBorder(
                                isLive ? Color.msLive : Color.msGridLine,
                                lineWidth: isLive ? 0 : 1
                            )
                    )
            )
            .shadow(
                color: isLive ? Color.msLive.opacity(0.3) : .clear,
                radius: isLive ? 6 : 0
            )
        }
        .disabled(!motionStageService.isConnected)
        .opacity(motionStageService.isConnected ? 1 : 0.3)
    }
}

// MARK: - Previews

#if DEBUG

#Preview("Ready") {
    PreviewHarness(connection: .connected(sessionID: "preview")) {
        LiveButton()
            .padding(40)
            .background(Color.msSurface)
    }
}

#Preview("Live") {
    PreviewHarness(connection: .connected(sessionID: "preview"), mode: .live) {
        LiveButton()
            .padding(40)
            .background(Color.msSurface)
    }
}

#endif
