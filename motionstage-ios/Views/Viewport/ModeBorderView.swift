import SwiftUI
import MotionStageClient

struct ModeBorderView: View {
    let mode: RuntimeMode

    @State private var pulseOpacity: Double = 0.6

    var body: some View {
        if mode != .idle {
            RoundedRectangle(cornerRadius: 4)
                .strokeBorder(borderColor, lineWidth: 2)
                .opacity(mode == .live ? pulseOpacity : 1.0)
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .onAppear {
                    startPulseIfNeeded()
                }
                .onChange(of: mode) { oldValue, newValue in
                    startPulseIfNeeded()
                }
        }
    }
    
    private func startPulseIfNeeded() {
        if mode == .live {
            withAnimation(.easeInOut(duration: 1.5).repeatForever(autoreverses: true)) {
                pulseOpacity = 1.0
            }
        } else {
            // Stop the animation by removing it
            withAnimation(.linear(duration: 0)) {
                pulseOpacity = 0.6
            }
        }
    }

    private var borderColor: Color {
        switch mode {
        case .idle: .clear
        case .live: .msLive
        case .recording: .msRecording
        case .playback: .clear // TODO: Replace with color.
        }
    }
}
