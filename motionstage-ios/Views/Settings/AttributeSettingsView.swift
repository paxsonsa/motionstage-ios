import MotionStageClient
import SwiftUI

struct AttributeSettingsView: View {
    @Environment(MotionStageService.self) private var motionStageService
    @Environment(MotionPipeline.self) private var pipeline

    var body: some View {
        @Bindable var pipe = pipeline

        VStack(alignment: .leading, spacing: 16) {
            Text("Camera Attributes")
                .font(.headline)

            VStack(spacing: 12) {
                SliderRow(
                    label: "Focal Length",
                    value: $pipe.focalLength,
                    range: 12...200,
                    unit: "mm",
                    attribute: StandardAttributes.cameraFocalLength
                )

                SliderRow(
                    label: "Focus Distance",
                    value: $pipe.focusDistance,
                    range: 0.1...100,
                    unit: "m",
                    attribute: StandardAttributes.cameraFocusDistance
                )

                SliderRow(
                    label: "Aperture",
                    value: $pipe.aperture,
                    range: 1.0...22,
                    unit: "f/",
                    attribute: StandardAttributes.cameraAperture
                )
            }
        }
        .padding()
    }
}

private struct SliderRow: View {
    let label: String
    @Binding var value: Float
    let range: ClosedRange<Float>
    let unit: String
    let attribute: String

    @Environment(MotionStageService.self) private var motionStageService

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label)
                    .font(.system(size: 12))
                Spacer()
                Text(String(format: unit == "f/" ? "f/%.1f" : "%.1f %@", value, unit))
                    .font(.msHUD)
                    .foregroundStyle(Color.msHUD)
            }

            Slider(value: $value, in: range)
                .onChange(of: value) {
                    motionStageService.sendFloat(attribute: attribute, value: value)
                }
        }
    }
}
