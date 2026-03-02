import simd
import SwiftUI

struct ReticleView: View {
    let sample: MotionSample?

    private let reticleSize: CGFloat = 40

    var body: some View {
        let offset = reticleOffset(from: sample)
        let offsetX = offset.x
        let offsetY = offset.y
        let velocityMag = sample.map { sqrt($0.velocity.x * $0.velocity.x + $0.velocity.y * $0.velocity.y + $0.velocity.z * $0.velocity.z) } ?? 0
        let scale = 1.0 + CGFloat(min(velocityMag, 2.0)) * 0.3

        Canvas { context, size in
            let cx = size.width / 2 + offsetX
            let cy = size.height / 2 + offsetY
            let half = reticleSize * scale / 2
            let gap: CGFloat = 6 * scale

            let color: Color = .msHUD.opacity(0.6)

            // Horizontal lines
            var left = Path()
            left.move(to: CGPoint(x: cx - half, y: cy))
            left.addLine(to: CGPoint(x: cx - gap, y: cy))
            context.stroke(left, with: .color(color), lineWidth: 1)

            var right = Path()
            right.move(to: CGPoint(x: cx + gap, y: cy))
            right.addLine(to: CGPoint(x: cx + half, y: cy))
            context.stroke(right, with: .color(color), lineWidth: 1)

            // Vertical lines
            var top = Path()
            top.move(to: CGPoint(x: cx, y: cy - half))
            top.addLine(to: CGPoint(x: cx, y: cy - gap))
            context.stroke(top, with: .color(color), lineWidth: 1)

            var bottom = Path()
            bottom.move(to: CGPoint(x: cx, y: cy + gap))
            bottom.addLine(to: CGPoint(x: cx, y: cy + half))
            context.stroke(bottom, with: .color(color), lineWidth: 1)

            // Center dot
            let dotRect = CGRect(x: cx - 1.5, y: cy - 1.5, width: 3, height: 3)
            context.fill(Path(ellipseIn: dotRect), with: .color(color))
        }
    }

    private func reticleOffset(from sample: MotionSample?) -> CGPoint {
        guard let sample else { return .zero }

        let hasPosition = abs(sample.position.x) > 0.001
            || abs(sample.position.y) > 0.001
            || abs(sample.position.z) > 0.001

        if hasPosition {
            return CGPoint(
                x: CGFloat(sample.position.x) * 20,
                y: CGFloat(sample.position.z) * 20
            )
        }

        // Derive offset from device tilt (pitch/roll from quaternion)
        let q = sample.rotation
        let pitch = atan2(2 * (q.real * q.imag.x + q.imag.y * q.imag.z),
                          1 - 2 * (q.imag.x * q.imag.x + q.imag.y * q.imag.y))
        let roll = atan2(2 * (q.real * q.imag.z + q.imag.x * q.imag.y),
                         1 - 2 * (q.imag.y * q.imag.y + q.imag.z * q.imag.z))

        let tiltScale: CGFloat = 15
        return CGPoint(
            x: CGFloat(roll) * tiltScale,
            y: CGFloat(-pitch) * tiltScale
        )
    }
}
