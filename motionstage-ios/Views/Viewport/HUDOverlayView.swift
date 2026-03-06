import MotionStageClient
import SwiftUI

struct HUDOverlayView: View {
    @Environment(MotionTrackingService.self) private var trackingService
    @Environment(MotionStageService.self) private var motionStageService
    @Environment(MotionPipeline.self) private var pipeline

    var body: some View {
        ZStack {
            VStack {
                HStack(spacing: 16) {
                    hudLabel(trackingService.trackingMode.rawValue)
                    Spacer()
                    if let sessionID = motionStageService.sessionID {
                        hudLabel(String(sessionID.prefix(8)))
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .safeAreaPadding(.top, 4)

                Spacer()
            }

            VStack {
                timecodeView
                    .padding(.top, 8)
                    .safeAreaPadding(.top, 4)
                Spacer()
            }

            VStack {
                Spacer()
                HStack {
                    positionLabel
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
            }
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

    private var positionLabel: some View {
        if let s = trackingService.currentSample {
            return AnyView(hudLabel(String(format: "POS  %.2f  %.2f  %.2f", s.position.x, s.position.y, s.position.z)))
        }
        return AnyView(hudLabel("POS  --  --  --"))
    }

    private func formatTimecode(_ totalSeconds: Double) -> String {
        let hours = Int(totalSeconds) / 3600
        let minutes = (Int(totalSeconds) % 3600) / 60
        let seconds = Int(totalSeconds) % 60
        let frames = Int((totalSeconds - Double(Int(totalSeconds))) * 30)
        return String(format: "%02d:%02d:%02d:%02d", hours, minutes, seconds, frames)
    }
}
