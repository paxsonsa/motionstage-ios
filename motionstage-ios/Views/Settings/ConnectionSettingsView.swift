import MotionStageClient
import SwiftUI

struct ConnectionSettingsView: View {
    @Environment(MotionStageService.self) private var motionStageService
    @Environment(VideoStreamingService.self) private var videoStreamingService

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Connection")
                .font(.headline)

            LabeledContent("Status") {
                Text(statusText)
                    .foregroundStyle(statusColor)
            }

            if let sessionID = motionStageService.sessionID {
                LabeledContent("Session ID") {
                    Text(sessionID)
                        .font(.msHUD)
                }
            }

            LabeledContent("Mode") {
                Text(modeText)
                    .font(.msHUD)
            }

            LabeledContent("Video") {
                Text(videoText)
                    .font(.msHUD)
            }

            LabeledContent("Server Video") {
                Text(serverVideoText)
                    .font(.msHUD)
                    .foregroundStyle(videoStreamingService.serverVideoAvailable ? .green : .secondary)
            }

            if motionStageService.isConnected {
                Button("Disconnect", role: .destructive) {
                    motionStageService.disconnect()
                }
            }
        }
        .padding()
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
        case .disconnected: .secondary
        case .connecting: .yellow
        case .connected: .green
        case .error: .red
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
        if !motionStageService.isConnected {
            return "Unavailable"
        }
        if videoStreamingService.serverVideoAvailable {
            return "Available"
        }
        if videoStreamingService.serverVideoDescriptorSet {
            return "Configured (No Frames)"
        }
        return "Unavailable"
    }
}
