import MotionStageClient
import SwiftUI

struct HUDOverlayView: View {
    @Environment(MotionTrackingService.self) private var trackingService
    @Environment(MotionStageService.self) private var motionStageService
    @Environment(MotionPipeline.self) private var pipeline

    @Binding var activeLensParam: LensParameter?
    @Binding var isMarkingMode: Bool
    var onConnectionTapped: (() -> Void)?
    var onTrackTapped: (() -> Void)?
    var onZeroOrigin: (() -> Void)?

    var body: some View {
        VStack(spacing: 0) {
            topStatusBar
            Spacer()
            bottomInfoBar
        }
    }

    // MARK: - Top Status Bar

    private var topStatusBar: some View {
        HStack(spacing: 0) {
            // Left: lens metadata (tappable to toggle ring)
            HStack(spacing: 2) {
                lensCell(
                    param: .focalLength,
                    value: String(format: "%.0f", pipeline.focalLength),
                    unit: "mm"
                )
                lensCell(
                    param: .aperture,
                    value: String(format: "f/%.1f", pipeline.aperture),
                    unit: ""
                )
                lensCell(
                    param: .focusDistance,
                    value: formatFocusDistance(pipeline.focusDistance),
                    unit: pipeline.focusDistance < 100 ? "m" : ""
                )
            }
            .padding(.leading, 12)

            Spacer()

            // Center: timecode
            timecodeDisplay

            Spacer()

            // Right: tracking + connection (tappable)
            HStack(spacing: 2) {
                Button {
                    onTrackTapped?()
                } label: {
                    statusCell(
                        value: trackingService.trackingMode.rawValue.uppercased(),
                        label: "TRACK"
                    )
                }

                Button {
                    onConnectionTapped?()
                } label: {
                    connectionCell
                }
            }
            .padding(.trailing, 12)
        }
        .safeAreaPadding(.horizontal)
        .frame(height: 44)
        .background(
            ZStack {
                Color.msSurface.opacity(0.92)
                modeTint
            }
            .ignoresSafeArea()
        )
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color.msGridLine.opacity(0.4)).frame(height: 0.5)
                .ignoresSafeArea()
        }
        .animation(.easeOut(duration: 0.3), value: motionStageService.runtimeMode)
    }

    private func lensCell(param: LensParameter, value: String, unit: String) -> some View {
        let isActive = activeLensParam == param
        let isMarking = isActive && isMarkingMode
        let tint = param.color

        return Button {
            if activeLensParam == param {
                if !isMarkingMode {
                    // 2nd tap → enter marking mode
                    isMarkingMode = true
                } else {
                    // 3rd tap → dismiss
                    activeLensParam = nil
                    isMarkingMode = false
                }
            } else {
                activeLensParam = param
                isMarkingMode = false
            }
            UISelectionFeedbackGenerator().selectionChanged()
        } label: {
            VStack(spacing: 2) {
                HStack(spacing: 1) {
                    Text(value)
                        .font(.msStatusValue)
                        .foregroundStyle(isActive ? tint : Color.msHUDBright)
                    if !unit.isEmpty {
                        Text(unit)
                            .font(.system(size: 9, weight: .medium, design: .monospaced))
                            .foregroundStyle(isActive ? tint.opacity(0.7) : Color.msHUDDim)
                    }
                }
                HStack(spacing: 3) {
                    if isMarking {
                        Image(systemName: "mappin")
                            .font(.system(size: 7, weight: .bold))
                            .foregroundStyle(tint.opacity(0.8))
                    }
                    Text(isMarking ? "MARK" : param.label)
                        .font(.msStatusLabel)
                        .foregroundStyle(isActive ? tint.opacity(0.8) : Color.msHUDDim)
                        .tracking(1.5)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 4)
                    .fill(isActive ? tint.opacity(isMarking ? 0.18 : 0.1) : Color.clear)
            )
            .animation(.easeOut(duration: 0.15), value: activeLensParam)
            .animation(.easeOut(duration: 0.15), value: isMarkingMode)
        }
    }

    private func statusCell(value: String, label: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.msStatusValue)
                .foregroundStyle(Color.msHUDBright)
            Text(label)
                .font(.msStatusLabel)
                .foregroundStyle(Color.msHUDDim)
                .tracking(1.5)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
    }

    private var timecodeDisplay: some View {
        let seconds = pipeline.timecodeSeconds
        let isRecording = motionStageService.runtimeMode == .recording
        let isLive = motionStageService.runtimeMode == .live
        let tc = formatTimecode(seconds)

        return HStack(spacing: 6) {
            if isRecording {
                Circle()
                    .fill(Color.msRecording)
                    .frame(width: 8, height: 8)
                    .shadow(color: Color.msRecording.opacity(0.6), radius: 4)
            } else if isLive {
                Circle()
                    .fill(Color.msLive)
                    .frame(width: 6, height: 6)
            }

            Text(tc)
                .font(.msTimecode)
                .foregroundStyle(
                    isRecording ? Color.msRecording :
                    isLive ? Color.msHUDBright :
                    Color.msHUD
                )
                .monospacedDigit()
        }
    }

    private var connectionCell: some View {
        VStack(spacing: 2) {
            HStack(spacing: 4) {
                Circle()
                    .fill(connectionColor)
                    .frame(width: 6, height: 6)
                    .shadow(color: connectionColor.opacity(0.4), radius: 2)
                if let sessionID = motionStageService.sessionID {
                    Text(String(sessionID.prefix(6)))
                        .font(.msStatusValue)
                        .foregroundStyle(Color.msHUDBright)
                } else {
                    Text("--")
                        .font(.msStatusValue)
                        .foregroundStyle(Color.msHUDDim)
                }
            }
            Text("SERVER")
                .font(.msStatusLabel)
                .foregroundStyle(Color.msHUDDim)
                .tracking(1.5)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
    }

    private var connectionColor: Color {
        switch motionStageService.connectionState {
        case .disconnected: Color.msHUDMuted
        case .connecting: Color.msWarning
        case .connected: Color.msConnected
        case .error: Color.msRecording
        }
    }

    // MARK: - Bottom Info Bar

    private var bottomInfoBar: some View {
        HStack(spacing: 0) {
            // Position axes (tappable to zero)
            Button {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                onZeroOrigin?()
            } label: {
                HStack(spacing: 14) {
                    positionAxis("X", value: trackingService.currentSample?.position.x)
                    positionAxis("Y", value: trackingService.currentSample?.position.y)
                    positionAxis("Z", value: trackingService.currentSample?.position.z)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Color.msHUD.opacity(0.04))
                )
            }
            .padding(.leading, 12)

            Spacer()

            // Mode badge
            modeBadge
                .padding(.trailing, 16)
        }
        .safeAreaPadding(.horizontal)
        .frame(height: 32)
        .background(
            ZStack {
                Color.msSurface.opacity(0.92)
                modeTint
            }
            .ignoresSafeArea()
        )
        .overlay(alignment: .top) {
            Rectangle().fill(Color.msGridLine.opacity(0.4)).frame(height: 0.5)
                .ignoresSafeArea()
        }
    }

    private func positionAxis(_ axis: String, value: Float?) -> some View {
        HStack(spacing: 3) {
            Text(axis)
                .font(.system(size: 9, weight: .bold, design: .default))
                .foregroundStyle(Color.msHUDDim)
            Text(value.map { String(format: "%+.3f", $0) } ?? " --.---")
                .font(.msReadout)
                .foregroundStyle(Color.msHUD)
                .monospacedDigit()
        }
    }

    private var modeBadge: some View {
        let mode = motionStageService.runtimeMode
        let text: String
        let color: Color

        if mode == .idle { text = "IDLE"; color = Color.msHUDDim }
        else if mode == .live { text = "LIVE"; color = Color.msLive }
        else if mode == .recording { text = "REC"; color = Color.msRecording }
        else if mode == .playback { text = "PLAY"; color = Color.msAccent }
        else { text = "---"; color = Color.msHUDDim }

        return Text(text)
            .font(.system(size: 10, weight: .black, design: .monospaced))
            .foregroundStyle(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(
                RoundedRectangle(cornerRadius: 3)
                    .fill(color.opacity(0.12))
                    .overlay(
                        RoundedRectangle(cornerRadius: 3)
                            .strokeBorder(color.opacity(0.25), lineWidth: 0.5)
                    )
            )
    }

    // MARK: - Mode Tint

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

    // MARK: - Formatting

    private func formatTimecode(_ totalSeconds: Double) -> String {
        let hours = Int(totalSeconds) / 3600
        let minutes = (Int(totalSeconds) % 3600) / 60
        let secs = Int(totalSeconds) % 60
        let frames = Int((totalSeconds - Double(Int(totalSeconds))) * 30)
        return String(format: "%02d:%02d:%02d:%02d", hours, minutes, secs, frames)
    }

    private func formatFocusDistance(_ distance: Float) -> String {
        if distance >= 100 { return "∞" }
        if distance >= 10 { return String(format: "%.0f", distance) }
        return String(format: "%.1f", distance)
    }
}

// MARK: - Previews

#if DEBUG

#Preview("Idle — Disconnected", traits: .landscapeLeft) {
    PreviewHarness {
        ZStack {
            Color.msBackground
            HUDOverlayView(activeLensParam: .constant(nil), isMarkingMode: .constant(false))
        }
    }
}

#Preview("Live — Focus Active", traits: .landscapeLeft) {
    PreviewHarness(
        connection: .connected(sessionID: "preview"),
        mode: .live,
        sample: PreviewData.activeSample,
        timecode: 23.4,
        focalLength: 50,
        focusDistance: 2.0,
        aperture: 2.8
    ) {
        ZStack {
            Color.msBackground
            HUDOverlayView(activeLensParam: .constant(.focusDistance), isMarkingMode: .constant(false))
        }
    }
}

#Preview("Live — Marking Mode", traits: .landscapeLeft) {
    PreviewHarness(
        connection: .connected(sessionID: "preview"),
        mode: .live,
        sample: PreviewData.activeSample,
        timecode: 23.4,
        focalLength: 50,
        focusDistance: 2.0,
        aperture: 2.8
    ) {
        ZStack {
            Color.msBackground
            HUDOverlayView(activeLensParam: .constant(.focusDistance), isMarkingMode: .constant(true))
        }
    }
}

#Preview("Recording", traits: .landscapeLeft) {
    PreviewHarness(
        connection: .connected(sessionID: "preview"),
        mode: .recording,
        sample: PreviewData.activeSample,
        timecode: 64.5,
        focalLength: 85,
        aperture: 1.8
    ) {
        ZStack {
            Color.msBackground
            HUDOverlayView(activeLensParam: .constant(nil), isMarkingMode: .constant(false))
        }
    }
}

#endif
