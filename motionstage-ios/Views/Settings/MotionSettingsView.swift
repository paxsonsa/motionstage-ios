import simd
import SwiftUI

struct MotionSettingsView: View {
    @Environment(MotionTrackingService.self) private var trackingService
    @Environment(MotionPipeline.self) private var pipeline

    var body: some View {
        @Bindable var tracking = trackingService
        @Bindable var pipe = pipeline

        VStack(alignment: .leading, spacing: 16) {
            Text("Motion Tracking")
                .font(.headline)

            Picker("Tracking Mode", selection: $tracking.trackingMode) {
                ForEach(TrackingMode.allCases, id: \.self) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .onChange(of: trackingService.trackingMode) {
                trackingService.stop()
                trackingService.start()
            }

            Button("Reset Origin") {
                trackingService.resetOrigin()
            }

            Divider()

            Text("Position Scale")
                .font(.subheadline)

            Picker("Units", selection: $pipe.positionUnitPreset) {
                ForEach(PositionUnitPreset.allCases, id: \.self) { preset in
                    Text(preset.rawValue).tag(preset)
                }
            }
            .pickerStyle(.segmented)

            HStack(spacing: 12) {
                Text("Factor")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField("1.0", value: $pipe.positionScaleFactor, format: .number.precision(.fractionLength(0...4)))
                    .keyboardType(.decimalPad)
                    .textFieldStyle(.roundedBorder)
            }

            LabeledContent("Effective Scale") {
                Text(String(format: "%.3f×", pipeline.positionScale))
                    .font(.msHUD)
            }

            Button("Reset Scale") {
                pipeline.positionUnitPreset = .meters
                pipeline.positionScaleFactor = 1.0
            }
            .font(.caption)

            if let sample = trackingService.currentSample {
                GroupBox("Current Sample") {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(String(format: "Position: %.3f, %.3f, %.3f", sample.position.x, sample.position.y, sample.position.z))
                        Text(String(format: "Rotation: %.3f, %.3f, %.3f, %.3f", sample.rotation.imag.x, sample.rotation.imag.y, sample.rotation.imag.z, sample.rotation.real))
                        Text(String(format: "Velocity: %.3f, %.3f, %.3f", sample.velocity.x, sample.velocity.y, sample.velocity.z))
                    }
                    .font(.msHUD)
                }
            }
        }
        .padding()
    }
}
