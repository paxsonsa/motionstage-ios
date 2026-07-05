import MotionStageClient
import SwiftUI

struct AttributeSettingsView: View {
    @Environment(MotionStageService.self) private var motionStageService
    @Environment(MotionPipeline.self) private var pipeline

    var body: some View {
        @Bindable var pipe = pipeline

        VStack(alignment: .leading, spacing: 20) {
            settingsSectionHeader("LENS")

            VStack(spacing: 1) {
                CinemaSliderRow(
                    label: "Focal Length",
                    value: $pipe.focalLength,
                    range: 12...200,
                    displayFormat: "%.0f mm",
                    attribute: StandardAttributes.cameraFocalLength,
                    accentColor: Color.msAccent
                )

                CinemaSliderRow(
                    label: "Focus Distance",
                    value: $pipe.focusDistance,
                    range: 0.1...100,
                    displayFormat: "%.1f m",
                    attribute: StandardAttributes.cameraFocusDistance,
                    accentColor: Color.msAccent
                )

                CinemaSliderRow(
                    label: "Aperture",
                    value: $pipe.aperture,
                    range: 1.0...22,
                    displayFormat: "f/%.1f",
                    attribute: StandardAttributes.cameraAperture,
                    accentColor: Color.msAccent
                )
            }
            .clipShape(RoundedRectangle(cornerRadius: 8))
        }
        .padding(20)
    }
}

// MARK: - Cinema-Style Slider Row

private struct CinemaSliderRow: View {
    let label: String
    @Binding var value: Float
    let range: ClosedRange<Float>
    let displayFormat: String
    let attribute: String
    var accentColor: Color = Color.msLive

    @Environment(MotionStageService.self) private var motionStageService

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(label.uppercased())
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Color.msHUDDim)
                    .tracking(1)
                Spacer()
                Text(String(format: displayFormat, value))
                    .font(.system(size: 14, weight: .semibold, design: .monospaced))
                    .foregroundStyle(accentColor)
                    .monospacedDigit()
            }

            // Styled slider track
            GeometryReader { geo in
                let normalized = CGFloat((value - range.lowerBound) / (range.upperBound - range.lowerBound))
                let fillWidth = normalized * geo.size.width

                ZStack(alignment: .leading) {
                    // Track background
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color.msGridLine)
                        .frame(height: 4)

                    // Fill
                    RoundedRectangle(cornerRadius: 2)
                        .fill(accentColor.opacity(0.6))
                        .frame(width: fillWidth, height: 4)

                    // Thumb — cinema knob
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [Color(white: 0.35), Color(white: 0.15)],
                                center: .topLeading,
                                startRadius: 0,
                                endRadius: 12
                            )
                        )
                        .overlay(
                            Circle()
                                .strokeBorder(accentColor.opacity(0.5), lineWidth: 1.5)
                        )
                        .frame(width: 20, height: 20)
                        .offset(x: fillWidth - 10)
                        .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
                }
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { drag in
                            let fraction = Float(drag.location.x / geo.size.width)
                            let clamped = min(max(fraction, 0), 1)
                            value = range.lowerBound + clamped * (range.upperBound - range.lowerBound)
                            motionStageService.sendFloat(attribute: attribute, value: value)
                        }
                )
            }
            .frame(height: 20)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(Color.msSurface)
    }
}

// MARK: - Previews

#if DEBUG

#Preview("Camera Attributes") {
    PreviewHarness(
        connection: .connected(sessionID: "preview"),
        focalLength: 50,
        focusDistance: 2.0,
        aperture: 2.8
    ) {
        ScrollView {
            AttributeSettingsView()
        }
        .background(Color.msBackground)
    }
}

#endif
