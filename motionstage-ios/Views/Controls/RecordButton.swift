import MotionStageClient
import SwiftUI
import UIKit

struct RecordButton: View {
    @Environment(MotionStageService.self) private var motionStageService
    @Environment(MotionPipeline.self) private var pipeline
    @Environment(MotionTrackingService.self) private var trackingService

    @State private var tallyPulse = false

    private var isRecording: Bool {
        motionStageService.runtimeMode == .recording
    }

    var body: some View {
        Button {
            UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
            if isRecording {
                motionStageService.setMode(.idle)
                pipeline.stop()
            } else {
                trackingService.start()
                pipeline.resetTimecode()
                pipeline.start()
                motionStageService.setMode(.recording)
            }
        } label: {
            ZStack {
                // Outer ring — chrome bezel
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(white: 0.25),
                                Color(white: 0.12),
                                Color(white: 0.20),
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 68, height: 68)

                // Inner ring — dark inset
                Circle()
                    .fill(Color(white: 0.06))
                    .frame(width: 60, height: 60)

                if isRecording {
                    // Tally glow
                    Circle()
                        .fill(Color.msRecording.opacity(tallyPulse ? 0.15 : 0.05))
                        .frame(width: 60, height: 60)

                    // Stop square
                    RoundedRectangle(cornerRadius: 5)
                        .fill(Color.white)
                        .frame(width: 22, height: 22)
                } else {
                    // Record dot
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [
                                    Color(red: 1.0, green: 0.15, blue: 0.15),
                                    Color.msRecording,
                                ],
                                center: .center,
                                startRadius: 0,
                                endRadius: 22
                            )
                        )
                        .frame(width: 44, height: 44)
                }
            }
            .shadow(
                color: isRecording ? Color.msRecording.opacity(0.4) : .clear,
                radius: isRecording ? 8 : 0
            )
        }
        .disabled(!motionStageService.isConnected)
        .opacity(motionStageService.isConnected ? 1 : 0.3)
        .onChange(of: isRecording) {
            if isRecording {
                withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) {
                    tallyPulse = true
                }
            } else {
                withAnimation(.linear(duration: 0)) {
                    tallyPulse = false
                }
            }
        }
    }
}

// MARK: - Previews

#if DEBUG

#Preview("Ready") {
    PreviewHarness(connection: .connected(sessionID: "preview")) {
        RecordButton()
            .padding(40)
            .background(Color.msSurface)
    }
}

#Preview("Recording") {
    PreviewHarness(connection: .connected(sessionID: "preview"), mode: .recording) {
        RecordButton()
            .padding(40)
            .background(Color.msSurface)
    }
}

#Preview("Disabled") {
    PreviewHarness {
        RecordButton()
            .padding(40)
            .background(Color.msSurface)
    }
}

#endif
