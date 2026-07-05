import simd
import SwiftUI

struct ReticleView: View {
    let sample: MotionSample?

    private let reticleSize: CGFloat = 44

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
            let gap: CGFloat = 7 * scale
            let lineWidth: CGFloat = 1.0

            let color: Color = .msHUD.opacity(0.5)
            let brightColor: Color = .msHUDBright.opacity(0.3)

            // Horizontal lines
            var left = Path()
            left.move(to: CGPoint(x: cx - half, y: cy))
            left.addLine(to: CGPoint(x: cx - gap, y: cy))
            context.stroke(left, with: .color(color), lineWidth: lineWidth)

            var right = Path()
            right.move(to: CGPoint(x: cx + gap, y: cy))
            right.addLine(to: CGPoint(x: cx + half, y: cy))
            context.stroke(right, with: .color(color), lineWidth: lineWidth)

            // Vertical lines
            var top = Path()
            top.move(to: CGPoint(x: cx, y: cy - half))
            top.addLine(to: CGPoint(x: cx, y: cy - gap))
            context.stroke(top, with: .color(color), lineWidth: lineWidth)

            var bottom = Path()
            bottom.move(to: CGPoint(x: cx, y: cy + gap))
            bottom.addLine(to: CGPoint(x: cx, y: cy + half))
            context.stroke(bottom, with: .color(color), lineWidth: lineWidth)

            // Corner ticks (cinema camera style)
            let tickLen: CGFloat = 6 * scale
            let cornerInset = half * 0.7

            for (dx, dy) in [(-1.0, -1.0), (1.0, -1.0), (-1.0, 1.0), (1.0, 1.0)] as [(CGFloat, CGFloat)] {
                // Horizontal tick
                var hTick = Path()
                hTick.move(to: CGPoint(x: cx + dx * cornerInset, y: cy + dy * cornerInset))
                hTick.addLine(to: CGPoint(x: cx + dx * (cornerInset + tickLen), y: cy + dy * cornerInset))
                context.stroke(hTick, with: .color(brightColor), lineWidth: 0.5)

                // Vertical tick
                var vTick = Path()
                vTick.move(to: CGPoint(x: cx + dx * cornerInset, y: cy + dy * cornerInset))
                vTick.addLine(to: CGPoint(x: cx + dx * cornerInset, y: cy + dy * (cornerInset + tickLen)))
                context.stroke(vTick, with: .color(brightColor), lineWidth: 0.5)
            }

            // Center dot — small, precise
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

// MARK: - Previews

#if DEBUG

#Preview("Static", traits: .landscapeLeft) {
    ZStack {
        Color.msBackground
        ReticleView(sample: nil)
    }
    .preferredColorScheme(.dark)
}

#Preview("With Motion", traits: .landscapeLeft) {
    ZStack {
        Color.msBackground
        ReticleView(sample: PreviewData.activeSample)
    }
    .preferredColorScheme(.dark)
}

#endif
