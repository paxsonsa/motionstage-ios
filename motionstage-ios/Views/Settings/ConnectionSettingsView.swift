import MotionStageClient
import SwiftUI

struct ConnectionSettingsView: View {
    @Environment(MotionStageService.self) private var motionStageService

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
        switch motionStageService.runtimeMode {
        case .idle: "Idle"
        case .live: "Live"
        case .recording: "Recording"
        case .playback: "Playback"
        }
    }
}
