import simd
import SwiftUI

struct MotionGridView: View {
    let sample: MotionSample?

    private let gridSpacing: CGFloat = 40
    private let lineWidth: CGFloat = 0.5

    var body: some View {
        let offset = gridOffset(from: sample)

        Canvas { context, size in
            let cols = Int(size.width / gridSpacing) + 4
            let rows = Int(size.height / gridSpacing) + 4

            let baseX = offset.x.truncatingRemainder(dividingBy: gridSpacing)
            let baseY = offset.y.truncatingRemainder(dividingBy: gridSpacing)

            for i in 0...cols {
                let x = CGFloat(i) * gridSpacing + baseX - gridSpacing
                var path = Path()
                path.move(to: CGPoint(x: x, y: 0))
                path.addLine(to: CGPoint(x: x, y: size.height))
                context.stroke(path, with: .color(.msGridLine), lineWidth: lineWidth)
            }

            for j in 0...rows {
                let y = CGFloat(j) * gridSpacing + baseY - gridSpacing
                var path = Path()
                path.move(to: CGPoint(x: 0, y: y))
                path.addLine(to: CGPoint(x: size.width, y: y))
                context.stroke(path, with: .color(.msGridLine), lineWidth: lineWidth)
            }
        }
    }

    private func gridOffset(from sample: MotionSample?) -> CGPoint {
        guard let sample else { return .zero }

        // Use ARKit position when tracking; fall back to rotation tilt if near-zero
        let hasPosition = abs(sample.position.x) > 0.001
            || abs(sample.position.y) > 0.001
            || abs(sample.position.z) > 0.001

        if hasPosition {
            // Increased parallax for depth: grid moves more than reticle
            return CGPoint(
                x: CGFloat(sample.position.x) * 150,  // Was 100, now 150 for more depth
                y: CGFloat(sample.position.z) * 150   // Was 100, now 150 for more depth
            )
        }

        // Derive offset from device tilt (pitch/roll from quaternion)
        let q = sample.rotation
        let pitch = atan2(2 * (q.real * q.imag.x + q.imag.y * q.imag.z),
                          1 - 2 * (q.imag.x * q.imag.x + q.imag.y * q.imag.y))
        let roll = atan2(2 * (q.real * q.imag.z + q.imag.x * q.imag.y),
                         1 - 2 * (q.imag.y * q.imag.y + q.imag.z * q.imag.z))

        // Increased parallax for depth: grid moves significantly more than reticle
        let tiltScale: CGFloat = 120  // Was 80, now 120 for more depth
        return CGPoint(
            x: -(CGFloat(roll) * tiltScale),
            y: -(CGFloat(-pitch) * tiltScale)
        )
    }
}
