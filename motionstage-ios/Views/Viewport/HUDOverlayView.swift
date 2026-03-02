import MotionStageClient
import SwiftUI

struct HUDOverlayView: View {
    @Environment(MotionTrackingService.self) private var trackingService
    @Environment(MotionStageService.self) private var motionStageService
    @Environment(MotionPipeline.self) private var pipeline

    var body: some View {
        VStack {
            HStack(spacing: 16) {
                // Tracking mode
                hudLabel(trackingService.trackingMode.rawValue)

                Spacer()

                // Position
                if let s = trackingService.currentSample {
                    hudLabel(String(format: "POS  %.2f  %.2f  %.2f", s.position.x, s.position.y, s.position.z))
                } else {
                    hudLabel("POS  --  --  --")
                }

                Spacer()

                // Timecode
                timecodeView

                Spacer()

                // Velocity
                if let s = trackingService.currentSample {
                    let mag = sqrt(s.velocity.x * s.velocity.x + s.velocity.y * s.velocity.y + s.velocity.z * s.velocity.z)
                    hudLabel(String(format: "VEL %.2f", mag))
                } else {
                    hudLabel("VEL --")
                }

                Spacer()

                // Session
                if let sessionID = motionStageService.sessionID {
                    hudLabel(String(sessionID.prefix(8)))
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)

            Spacer()
        }
    }

    private var timecodeView: some View {
        let seconds = pipeline.timecodeSeconds
        let isRecording = motionStageService.runtimeMode == .recording
        let tc = formatTimecode(seconds)

        return HStack(spacing: 4) {
            if isRecording {
                Circle()
                    .fill(Color.msRecording)
                    .frame(width: 8, height: 8)
            }
            Text(tc)
                .font(.msTimecode)
                .foregroundStyle(isRecording ? Color.msRecording : Color.msHUD)
                .monospacedDigit()
        }
    }

    private func hudLabel(_ text: String) -> some View {
        Text(text)
            .font(.msHUD)
            .foregroundStyle(Color.msHUD)
    }

    private func formatTimecode(_ totalSeconds: Double) -> String {
        let hours = Int(totalSeconds) / 3600
        let minutes = (Int(totalSeconds) % 3600) / 60
        let seconds = Int(totalSeconds) % 60
        let frames = Int((totalSeconds - Double(Int(totalSeconds))) * 30)
        return String(format: "%02d:%02d:%02d:%02d", hours, minutes, seconds, frames)
    }
}
