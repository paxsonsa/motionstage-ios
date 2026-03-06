import SwiftUI

struct SidebarView: View {
    @Environment(MotionStageService.self) private var motionStageService
    @Binding var showConnectionSheet: Bool
    @Binding var showSettings: Bool

    var body: some View {
        VStack(spacing: 0) {
            // Connection indicator
            Button {
                showConnectionSheet = true
            } label: {
                Circle()
                    .fill(connectionColor)
                    .frame(width: 12, height: 12)
                    .padding(16)
            }
            .padding(.top, 4)

            Divider().background(Color.msGridLine)

            Spacer()

            // Live toggle
            LiveButton()

            Spacer().frame(height: 16)

            // Video toggle
            VideoButton()

            Spacer().frame(height: 16)

            // Record button
            RecordButton()

            Spacer().frame(height: 16)

            // Reset button
            ResetButton()

            Spacer().frame(height: 16)

            // Set ARKit origin to current position
            SetOriginButton()

            Spacer()

            Divider().background(Color.msGridLine)

            // Settings
            Button {
                showSettings = true
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 20))
                    .foregroundStyle(Color.msHUD)
                    .frame(width: 64, height: 48)
            }
            .padding(.bottom, 4)
        }
        .safeAreaPadding(.vertical)
        .frame(width: 64)
        .background(Color.msSurface)
    }

    private var connectionColor: Color {
        switch motionStageService.connectionState {
        case .disconnected: .gray
        case .connecting: .yellow
        case .connected: .green
        case .error: .red
        }
    }
}

private struct VideoButton: View {
    @Environment(MotionStageService.self) private var motionStageService
    @Environment(VideoStreamingService.self) private var videoStreamingService

    private var isEnabled: Bool {
        videoStreamingService.state.isEnabled
    }

    private var canToggle: Bool {
        guard motionStageService.isConnected else { return false }
        if isEnabled {
            return true
        }
        return videoStreamingService.serverVideoAvailable
    }

    var body: some View {
        Button {
            videoStreamingService.toggle()
        } label: {
            Text("VIDEO")
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundStyle(isEnabled ? .white : Color.msHUD)
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 4)
                        .fill(isEnabled ? Color.msLive : Color.clear)
                        .overlay(
                            RoundedRectangle(cornerRadius: 4)
                                .strokeBorder(isEnabled ? Color.msLive : Color.msHUD.opacity(0.4), lineWidth: 1)
                        )
                )
        }
        .disabled(!canToggle)
        .opacity(canToggle ? 1 : 0.3)
    }
}
