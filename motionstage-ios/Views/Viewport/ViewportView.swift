import MotionStageClient
import SwiftUI

struct ViewportView: View {
    @Environment(MotionTrackingService.self) private var trackingService
    @Environment(MotionStageService.self) private var motionStageService
    @Environment(VideoStreamingService.self) private var videoStreamingService
    @Environment(MotionPipeline.self) private var pipeline
    var onConnectTapped: (() -> Void)?
    var onTrackSettingsTapped: (() -> Void)?

    @State private var activeLensParam: LensParameter?
    @State private var isMarkingMode = false
    @State private var lensMarks: [LensParameter: [Float]] = [:]

    var body: some View {
        ZStack {
            Color.msBackground

            // Video or grid
            if videoStreamingService.state.isEnabled {
                VideoRendererView()
                videoStatusOverlay
            } else {
                MotionGridView_Metal(sample: trackingService.currentSample)
            }

            // Reticle
            ReticleView(sample: trackingService.currentSample)

            // Connect prompt (when disconnected)
            if !motionStageService.isConnected {
                ConnectPromptView {
                    onConnectTapped?()
                }
            }

            // Lens ring (left edge, behind HUD)
            // GeometryReader prevents the tall ring from expanding the ZStack
            if motionStageService.isConnected, let param = activeLensParam {
                GeometryReader { geo in
                    lensRingOverlay(param)
                        .frame(width: geo.size.width, height: geo.size.height)
                }
                .allowsHitTesting(true)
            }

            // Reconnecting indicator (driven by the SDK connection-event stream)
            reconnectOverlay

            // Cinema HUD (top status bar + bottom info bar) — on top of everything
            HUDOverlayView(
                activeLensParam: $activeLensParam,
                isMarkingMode: $isMarkingMode,
                onConnectionTapped: { onConnectTapped?() },
                onTrackTapped: { onTrackSettingsTapped?() },
                onZeroOrigin: {
                    motionStageService.resetScene()
                }
            )
            .id("hud")
        }
        .onChange(of: activeLensParam) { _, _ in
            isMarkingMode = false
        }
    }

    // MARK: - Reconnecting indicator

    @ViewBuilder
    private var reconnectOverlay: some View {
        switch motionStageService.reconnect {
        case .stable:
            EmptyView()
        case .reconnecting(let attempt):
            reconnectBanner(
                text: "RECONNECTING… (\(attempt))",
                color: Color.msWarning,
                showsSpinner: true
            )
        case .failed(let message):
            reconnectBanner(
                text: "RECONNECT FAILED — \(message)",
                color: Color.msRecording,
                showsSpinner: false
            )
        }
    }

    private func reconnectBanner(text: String, color: Color, showsSpinner: Bool) -> some View {
        VStack {
            Spacer().frame(height: 52)
            HStack(spacing: 8) {
                if showsSpinner {
                    ProgressView().controlSize(.mini).tint(color)
                } else {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(color)
                }
                Text(text)
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(color)
                    .tracking(1)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(
                Capsule()
                    .fill(Color.msSurface.opacity(0.95))
                    .overlay(Capsule().strokeBorder(color.opacity(0.4), lineWidth: 0.5))
            )
            Spacer()
        }
        .allowsHitTesting(false)
        .transition(.opacity)
    }

    // MARK: - Video status overlay

    @ViewBuilder
    private var videoStatusOverlay: some View {
        switch videoStreamingService.state {
        case .enabling:
            videoStatusBadge(text: "NEGOTIATING VIDEO…", color: Color.msLive, showsSpinner: true)
        case .error(let message):
            videoStatusBadge(text: message, color: Color.msRecording, showsSpinner: false)
        case .enabled:
            if isVideoStalled {
                videoStatusBadge(text: "WAITING FOR FRAMES…", color: Color.msWarning, showsSpinner: true)
            }
        case .disabled:
            EmptyView()
        }
    }

    /// Enabled but the server reports no recent frame (or none yet).
    private var isVideoStalled: Bool {
        guard let ageMs = videoStreamingService.serverVideoLastFrameAgeMs else { return true }
        return ageMs > 2000
    }

    private func videoStatusBadge(text: String, color: Color, showsSpinner: Bool) -> some View {
        VStack {
            Spacer()
            HStack(spacing: 8) {
                if showsSpinner {
                    ProgressView().controlSize(.mini).tint(color)
                }
                Text(text)
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(color)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(
                Capsule().fill(Color.black.opacity(0.55))
            )
            Spacer().frame(height: 60)
        }
        .allowsHitTesting(false)
    }

    private func lensRingOverlay(_ param: LensParameter) -> some View {
        @Bindable var pipe = pipeline

        let binding: Binding<Float> = switch param {
        case .focalLength: $pipe.focalLength
        case .focusDistance: $pipe.focusDistance
        case .aperture: $pipe.aperture
        }

        let marks = lensMarks[param, default: []]
        let tolerance = param.markTolerance

        return HStack {
            LensRingControl(
                parameter: param,
                value: binding,
                marks: marks,
                isMarkingMode: isMarkingMode,
                onChanged: { newValue in
                    let attr = switch param {
                    case .focalLength: StandardAttributes.cameraFocalLength
                    case .focusDistance: StandardAttributes.cameraFocusDistance
                    case .aperture: StandardAttributes.cameraAperture
                    }
                    motionStageService.sendFloat(attribute: attr, value: newValue)
                },
                onAddMark: {
                    let current: Float = switch param {
                    case .focalLength: pipeline.focalLength
                    case .focusDistance: pipeline.focusDistance
                    case .aperture: pipeline.aperture
                    }
                    var paramMarks = lensMarks[param, default: []]
                    if !paramMarks.contains(where: { abs($0 - current) < tolerance }) {
                        paramMarks.append(current)
                        lensMarks[param] = paramMarks
                    }
                },
                onRemoveMark: { markValue in
                    lensMarks[param, default: []].removeAll { abs($0 - markValue) < tolerance }
                    lensMarks[param] = lensMarks[param, default: []]
                },
                onClearMarks: {
                    lensMarks[param] = []
                }
            )
            .offset(x: -60)
            Spacer()
        }
    }
}

// MARK: - Connect Prompt

private struct ConnectPromptView: View {
    var onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(spacing: 14) {
                // Antenna icon with subtle glow
                ZStack {
                    Circle()
                        .fill(Color.msLive.opacity(0.08))
                        .frame(width: 64, height: 64)

                    Image(systemName: "antenna.radiowaves.left.and.right")
                        .font(.system(size: 28, weight: .light))
                        .foregroundStyle(Color.msHUD.opacity(0.6))
                }

                Text("CONNECT TO SERVER")
                    .font(.system(size: 13, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Color.msHUDBright.opacity(0.8))
                    .tracking(2)

                Text("Tap to discover or enter address")
                    .font(.system(size: 11, weight: .regular))
                    .foregroundStyle(Color.msHUDDim)
            }
            .padding(.horizontal, 40)
            .padding(.vertical, 28)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.msSurface.opacity(0.8))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .strokeBorder(Color.msGridLine.opacity(0.6), lineWidth: 0.5)
                    )
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Previews

#if DEBUG

#Preview("Disconnected", traits: .landscapeLeft) {
    PreviewHarness {
        ViewportView()
    }
}

#Preview("Live with Motion", traits: .landscapeLeft) {
    PreviewHarness(
        connection: .connected(sessionID: "preview"),
        mode: .live,
        sample: PreviewData.activeSample,
        timecode: 12.3
    ) {
        ViewportView()
    }
}

#Preview("Recording with Motion", traits: .landscapeLeft) {
    PreviewHarness(
        connection: .connected(sessionID: "preview"),
        mode: .recording,
        sample: PreviewData.activeSample,
        timecode: 12.3
    ) {
        ViewportView()
    }
}

#endif
