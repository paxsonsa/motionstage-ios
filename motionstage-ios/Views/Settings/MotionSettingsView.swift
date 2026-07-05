import simd
import SwiftUI

struct MotionSettingsView: View {
    @Environment(MotionTrackingService.self) private var trackingService
    @Environment(MotionPipeline.self) private var pipeline

    var body: some View {
        @Bindable var tracking = trackingService
        @Bindable var pipe = pipeline

        VStack(alignment: .leading, spacing: 20) {
            // Tracking
            settingsSectionHeader("TRACKING")

            VStack(spacing: 1) {
                HStack {
                    Text("Mode")
                        .font(.system(size: 13, weight: .regular))
                        .foregroundStyle(Color.msHUDBright)
                    Spacer()
                    Picker("", selection: $tracking.trackingMode) {
                        ForEach(TrackingMode.allCases, id: \.self) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: 200)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color.msSurface)
                .onChange(of: trackingService.trackingMode) {
                    trackingService.stop()
                    trackingService.start()
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 8))

            Button {
                trackingService.resetOrigin()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "scope")
                        .font(.system(size: 12))
                    Text("RESET ORIGIN")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .tracking(1)
                }
                .foregroundStyle(Color.msHUD)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .strokeBorder(Color.msGridLine, lineWidth: 0.5)
                )
            }

            // Position Scale
            settingsSectionHeader("POSITION SCALE")

            VStack(spacing: 1) {
                HStack {
                    Text("Units")
                        .font(.system(size: 13, weight: .regular))
                        .foregroundStyle(Color.msHUDBright)
                    Spacer()
                    Picker("", selection: $pipe.positionUnitPreset) {
                        ForEach(PositionUnitPreset.allCases, id: \.self) { preset in
                            Text(preset.rawValue).tag(preset)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: 280)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color.msSurface)

                HStack {
                    Text("Factor")
                        .font(.system(size: 13, weight: .regular))
                        .foregroundStyle(Color.msHUDBright)
                    Spacer()
                    TextField("1.0", value: $pipe.positionScaleFactor, format: .number.precision(.fractionLength(0...4)))
                        .keyboardType(.decimalPad)
                        .font(.msHUD)
                        .foregroundStyle(Color.msHUDBright)
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: 100)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 4)
                                .fill(Color.msBackground)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 4)
                                        .strokeBorder(Color.msGridLine, lineWidth: 0.5)
                                )
                        )
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color.msSurface)

                HStack {
                    Text("Effective Scale")
                        .font(.system(size: 13, weight: .regular))
                        .foregroundStyle(Color.msHUDBright)
                    Spacer()
                    Text(String(format: "%.3f×", pipeline.positionScale))
                        .font(.msHUD)
                        .foregroundStyle(Color.msAccent)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color.msSurface)
            }
            .clipShape(RoundedRectangle(cornerRadius: 8))

            Button {
                pipeline.positionUnitPreset = .meters
                pipeline.positionScaleFactor = 1.0
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 12))
                    Text("RESET SCALE")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .tracking(1)
                }
                .foregroundStyle(Color.msHUD)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .strokeBorder(Color.msGridLine, lineWidth: 0.5)
                )
            }

            // Current sample
            if let sample = trackingService.currentSample {
                settingsSectionHeader("LIVE SAMPLE")

                VStack(spacing: 1) {
                    sampleRow("Position", value: String(format: "%.3f, %.3f, %.3f", sample.position.x, sample.position.y, sample.position.z))
                    sampleRow("Rotation", value: String(format: "%.3f, %.3f, %.3f, %.3f", sample.rotation.imag.x, sample.rotation.imag.y, sample.rotation.imag.z, sample.rotation.real))
                    sampleRow("Velocity", value: String(format: "%.3f, %.3f, %.3f", sample.velocity.x, sample.velocity.y, sample.velocity.z))
                }
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
        }
        .padding(20)
    }

    private func sampleRow(_ label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 12, weight: .regular))
                .foregroundStyle(Color.msHUDDim)
            Spacer()
            Text(value)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(Color.msHUD)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Color.msSurface)
    }
}

// MARK: - Previews

#if DEBUG

#Preview("With Sample") {
    PreviewHarness(sample: PreviewData.activeSample) {
        ScrollView {
            MotionSettingsView()
        }
        .background(Color.msBackground)
    }
}

#endif
