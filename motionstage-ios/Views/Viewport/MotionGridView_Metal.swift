import simd
import SwiftUI

/// High-performance infinite grid view using Metal shaders.
/// Falls back to a Canvas-drawn grid when Metal shaders are unavailable (e.g. Xcode Previews).
struct MotionGridView_Metal: View {
    let sample: MotionSample?

    private let gridSpacing: Float = 40
    private let lineWidth: Float = 0.5

    // Scale factors for translation and rotation
    private let translationScale: Float = 150
    private let rotationScale: Float = 120

    @State private var metalAvailable = true

    var body: some View {
        let offset = gridOffset(from: sample)

        ZStack {
            Color.msBackground.ignoresSafeArea()

            if metalAvailable {
                TimelineView(.animation) { _ in
                    Rectangle()
                        .fill(Color.msBackground)
                        .visualEffect { content, proxy in
                            content
                                .colorEffect(
                                    ShaderLibrary.infiniteGrid(
                                        .float2(offset.x, offset.y),
                                        .float(gridSpacing),
                                        .float(lineWidth),
                                        .color(Color.msGridLine),
                                        .color(.clear)
                                    )
                                )
                        }
                        .ignoresSafeArea()
                }
                .onAppear {
                    // Metal shaders fail silently in previews; detect via ProcessInfo
                    if ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PLAYGROUNDS"] != nil {
                        metalAvailable = false
                    }
                }
            } else {
                canvasFallback(offset: offset)
                    .ignoresSafeArea()
            }
        }
    }

    // MARK: - Canvas Fallback (Previews)

    private func canvasFallback(offset: SIMD2<Float>) -> some View {
        Canvas { context, size in
            let spacing = CGFloat(gridSpacing)
            let ox = CGFloat(offset.x).truncatingRemainder(dividingBy: spacing)
            let oy = CGFloat(offset.y).truncatingRemainder(dividingBy: spacing)

            // Vertical lines
            var x = ox
            while x < size.width + spacing {
                var line = Path()
                line.move(to: CGPoint(x: x, y: 0))
                line.addLine(to: CGPoint(x: x, y: size.height))
                context.stroke(line, with: .color(Color.msGridLine), lineWidth: 0.5)
                x += spacing
            }

            // Horizontal lines
            var y = oy
            while y < size.height + spacing {
                var line = Path()
                line.move(to: CGPoint(x: 0, y: y))
                line.addLine(to: CGPoint(x: size.width, y: y))
                context.stroke(line, with: .color(Color.msGridLine), lineWidth: 0.5)
                y += spacing
            }
        }
    }

    // MARK: - Offset Calculation

    private func gridOffset(from sample: MotionSample?) -> SIMD2<Float> {
        guard let sample else { return .zero }

        let q = sample.rotation

        let yaw = atan2(2 * (q.real * q.imag.y + q.imag.x * q.imag.z),
                        1 - 2 * (q.imag.y * q.imag.y + q.imag.z * q.imag.z))

        let sinPitch = 2 * (q.real * q.imag.x - q.imag.z * q.imag.y)
        let pitch = abs(sinPitch) >= 1 ? copysign(.pi / 2, sinPitch) : asin(sinPitch)

        let roll = atan2(2 * (q.real * q.imag.z + q.imag.x * q.imag.y),
                         1 - 2 * (q.imag.x * q.imag.x + q.imag.z * q.imag.z))

        let translationX = sample.position.x * translationScale
        let translationY = sample.position.y * translationScale

        let yawOffset = yaw * rotationScale
        let pitchOffset = pitch * rotationScale
        let rollOffset = roll * rotationScale

        return SIMD2<Float>(
            -translationX - yawOffset - rollOffset,
            -translationY - pitchOffset
        )
    }
}

#Preview {
    MotionGridView_Metal(sample: .zero)
}
