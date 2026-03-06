import MotionStageClient
import SwiftUI

struct ViewportView: View {
    @Environment(MotionTrackingService.self) private var trackingService
    @Environment(MotionStageService.self) private var motionStageService
    @Environment(VideoStreamingService.self) private var videoStreamingService
    var onConnectTapped: (() -> Void)?

    var body: some View {
        ZStack {
            Color.msBackground

            if videoStreamingService.state.isEnabled {
                VideoRendererView()
            }

            if !videoStreamingService.state.isEnabled {
                MotionGridView(sample: trackingService.currentSample)
            }

            ReticleView(sample: trackingService.currentSample)

            if !motionStageService.isConnected {
                ConnectPromptView {
                    onConnectTapped?()
                }
            }

            HUDOverlayView()

            ModeBorderView(mode: motionStageService.runtimeMode)
        }
    }
}

private struct ConnectPromptView: View {
    var onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(spacing: 12) {
                Image(systemName: "antenna.radiowaves.left.and.right")
                    .font(.system(size: 32, weight: .light))
                    .foregroundStyle(Color.msHUD.opacity(0.5))

                Text("Connect to Server")
                    .font(.system(size: 15, weight: .medium, design: .monospaced))
                    .foregroundStyle(Color.msHUD.opacity(0.7))

                Text("Tap to discover or enter a server address")
                    .font(.system(size: 11, weight: .regular, design: .monospaced))
                    .foregroundStyle(Color.msHUD.opacity(0.4))
            }
            .padding(32)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color.msSurface.opacity(0.6))
                    .stroke(Color.msGridLine, lineWidth: 0.5)
            )
        }
        .buttonStyle(.plain)
    }
}
