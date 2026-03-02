import MotionStageClient
import SwiftUI

struct RecordButton: View {
    @Environment(MotionStageService.self) private var motionStageService
    @Environment(MotionPipeline.self) private var pipeline
    @Environment(MotionTrackingService.self) private var trackingService

    private var isRecording: Bool {
        motionStageService.runtimeMode == .recording
    }

    var body: some View {
        Button {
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
                Circle()
                    .strokeBorder(Color.msHUD, lineWidth: 2)
                    .frame(width: 44, height: 44)

                if isRecording {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color.white)
                        .frame(width: 16, height: 16)
                } else {
                    Circle()
                        .fill(Color.msRecording)
                        .frame(width: 32, height: 32)
                }
            }
        }
        .disabled(!motionStageService.isConnected)
        .opacity(motionStageService.isConnected ? 1 : 0.3)
    }
}
