import MotionStageClient
import SwiftUI

struct ConnectionSettingsView: View {
    @Environment(MotionStageService.self) private var motionStageService
    @Environment(VideoStreamingService.self) private var videoStreamingService

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            settingsSectionHeader("STATUS")

            VStack(spacing: 1) {
                settingsRow("Connection") {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(statusColor)
                            .frame(width: 6, height: 6)
                        Text(statusText)
                            .font(.msHUD)
                            .foregroundStyle(statusColor)
                    }
                }

                if let sessionID = motionStageService.sessionID {
                    settingsRow("Session") {
                        Text(sessionID)
                            .font(.msHUD)
                            .foregroundStyle(Color.msHUD)
                            .lineLimit(1)
                    }
                }

                settingsRow("Mode") {
                    Text(modeText)
                        .font(.msHUD)
                        .foregroundStyle(Color.msHUD)
                }

                settingsRow("Video Stream") {
                    Text(videoText)
                        .font(.msHUD)
                        .foregroundStyle(Color.msHUD)
                }

                settingsRow("Server Video") {
                    Text(serverVideoText)
                        .font(.msHUD)
                        .foregroundStyle(videoStreamingService.serverVideoAvailable ? Color.msConnected : Color.msHUDDim)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 8))

            if motionStageService.isConnected {
                Button {
                    motionStageService.disconnect()
                } label: {
                    Text("DISCONNECT")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(Color.msRecording)
                        .tracking(1)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 6)
                                .fill(Color.msRecording.opacity(0.1))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6)
                                        .strokeBorder(Color.msRecording.opacity(0.3), lineWidth: 0.5)
                                )
                        )
                }
            }
        }
        .padding(20)
    }

    private func settingsRow<V: View>(_ label: String, @ViewBuilder value: () -> V) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 13, weight: .regular))
                .foregroundStyle(Color.msHUDBright)
            Spacer()
            value()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color.msSurface)
    }

    private var statusText: String {
        switch motionStageService.connectionState {
        case .disconnected: "Disconnected"
        case .connecting: "Connecting..."
        case .connected: "Connected"
        case .error(let msg): "Error: \(msg)"
        }
    }

    private var statusColor: Color {
        switch motionStageService.connectionState {
        case .disconnected: Color.msHUDDim
        case .connecting: Color.msWarning
        case .connected: Color.msConnected
        case .error: Color.msRecording
        }
    }

    private var modeText: String {
        let mode = motionStageService.runtimeMode
        if mode == .idle { return "Idle" }
        if mode == .live { return "Live" }
        if mode == .recording { return "Recording" }
        if mode == .playback { return "Playback" }
        return "Custom"
    }

    private var videoText: String {
        switch videoStreamingService.state {
        case .disabled: return "Disabled"
        case .enabling: return "Enabling..."
        case .enabled: return "Enabled"
        case .error(let message): return "Error: \(message)"
        }
    }

    private var serverVideoText: String {
        if !motionStageService.isConnected { return "Unavailable" }
        if videoStreamingService.serverVideoAvailable { return "Available" }
        if videoStreamingService.serverVideoDescriptorSet { return "Configured (No Frames)" }
        return "Unavailable"
    }
}

// MARK: - Shared Settings Helpers

func settingsSectionHeader(_ title: String) -> some View {
    Text(title)
        .font(.system(size: 10, weight: .bold))
        .foregroundStyle(Color.msHUDDim)
        .tracking(2)
}

// MARK: - Previews

#if DEBUG

#Preview("Connected") {
    PreviewHarness(connection: .connected(sessionID: "preview-abc123"), serverVideoAvailable: true) {
        ScrollView {
            ConnectionSettingsView()
        }
        .background(Color.msBackground)
    }
}

#Preview("Disconnected") {
    PreviewHarness {
        ScrollView {
            ConnectionSettingsView()
        }
        .background(Color.msBackground)
    }
}

#endif
