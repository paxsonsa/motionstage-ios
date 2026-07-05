import MotionStageClient
import SwiftUI

struct SidebarView: View {
    @Environment(MotionStageService.self) private var motionStageService
    @Binding var showConnectionSheet: Bool
    @Binding var showSettings: Bool

    var body: some View {
        VStack(spacing: 0) {
            // Primary controls
            VStack(spacing: 14) {
                VideoButton()
                LiveButton()
            }
            .padding(.top, 10)

            Spacer()

            // Record — hero element (vertically centered)
            RecordButton()

            Spacer()

            // Utility controls
            ResetButton()

            separatorLine
                .padding(.vertical, 7)

            // Settings
            Button {
                showSettings = true
            } label: {
                VStack(spacing: 3) {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(Color.msHUD)
                    Text("SET")
                        .font(.msControlLabel)
                        .foregroundStyle(Color.msHUDDim)
                        .tracking(0.5)
                }
                .frame(width: 72, height: 48)
            }
            .padding(.bottom, 4)
        }
        .safeAreaPadding(.vertical)
        .frame(width: 84)
        .background(
            ZStack {
                Color.msSurface
                modeTint
            }
            .ignoresSafeArea()
        )
        .animation(.easeOut(duration: 0.3), value: motionStageService.runtimeMode)
    }

    private var modeTint: some View {
        let mode = motionStageService.runtimeMode
        if mode == .live {
            return Color.msLive.opacity(0.06)
        } else if mode == .recording {
            return Color.msRecording.opacity(0.08)
        } else {
            return Color.clear.opacity(0)
        }
    }

    private var separatorLine: some View {
        Rectangle()
            .fill(Color.msGridLine.opacity(0.5))
            .frame(height: 0.5)
            .padding(.horizontal, 8)
    }
}

// MARK: - Video Button

private struct VideoButton: View {
    @Environment(MotionStageService.self) private var motionStageService
    @Environment(VideoStreamingService.self) private var videoStreamingService

    private var isEnabled: Bool {
        videoStreamingService.state.isEnabled
    }

    private var canToggle: Bool {
        guard motionStageService.isConnected else { return false }
        if isEnabled { return true }
        return videoStreamingService.serverVideoAvailable
    }

    var body: some View {
        Button {
            videoStreamingService.toggle()
        } label: {
            VStack(spacing: 3) {
                Image(systemName: isEnabled ? "video.fill" : "video")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(isEnabled ? .white : Color.msHUD)
                Text("VIDEO")
                    .font(.msControlLabel)
                    .foregroundStyle(isEnabled ? .white : Color.msHUDDim)
                    .tracking(0.5)
            }
            .frame(width: 52, height: 42)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(isEnabled ? Color.msLive : Color.clear)
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .strokeBorder(
                                isEnabled ? Color.msLive : Color.msGridLine,
                                lineWidth: isEnabled ? 0 : 1
                            )
                    )
            )
        }
        .disabled(!canToggle)
        .opacity(canToggle ? 1 : 0.3)
    }
}

// MARK: - Previews

#if DEBUG

#Preview("Connected") {
    PreviewHarness(connection: .connected(sessionID: "preview")) {
        SidebarView(showConnectionSheet: .constant(false), showSettings: .constant(false))
    }
}

#Preview("Disconnected") {
    PreviewHarness {
        SidebarView(showConnectionSheet: .constant(false), showSettings: .constant(false))
    }
}

#Preview("Recording") {
    PreviewHarness(connection: .connected(sessionID: "preview"), mode: .recording) {
        SidebarView(showConnectionSheet: .constant(false), showSettings: .constant(false))
    }
}

#endif
