import simd
import SwiftUI

struct MotionGridView: View {
    let sample: MotionSample?

    private let gridSpacing: CGFloat = 40
    private let lineWidth: CGFloat = 0.5
    
    // Scale factors for translation and rotation
    private let translationScale: CGFloat = 150
    private let rotationScale: CGFloat = 120

    var body: some View {
        let offset = gridOffset(from: sample)

        TimelineView(.animation) { _ in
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
    }

    private func gridOffset(from sample: MotionSample?) -> CGPoint {
        guard let sample else { return .zero }

        let q = sample.rotation
        
        // Extract Euler angles from quaternion
        // Yaw (rotation around Y axis)
        let yaw = atan2(2 * (q.real * q.imag.y + q.imag.x * q.imag.z),
                        1 - 2 * (q.imag.y * q.imag.y + q.imag.z * q.imag.z))
        
        // Pitch (rotation around X axis)
        let sinPitch = 2 * (q.real * q.imag.x - q.imag.z * q.imag.y)
        let pitch = abs(sinPitch) >= 1 ? copysign(.pi / 2, sinPitch) : asin(sinPitch)
        
        // Roll (rotation around Z axis)
        let roll = atan2(2 * (q.real * q.imag.z + q.imag.x * q.imag.y),
                         1 - 2 * (q.imag.x * q.imag.x + q.imag.z * q.imag.z))
        
        // Translation offsets (x: left/right, y: up/down, z: depth - ignored)
        let translationX = CGFloat(sample.position.x) * translationScale
        let translationY = CGFloat(sample.position.y) * translationScale
        
        // Rotation offsets
        let yawOffset = CGFloat(yaw) * rotationScale
        let pitchOffset = CGFloat(pitch) * rotationScale
        let rollOffset = CGFloat(roll) * rotationScale
        
        // Combine translation and rotation
        // X-axis: affected by left/right translation, yaw, and roll
        // Y-axis: affected by up/down translation and pitch
        return CGPoint(
            x: -translationX - yawOffset - rollOffset,
            y: -translationY - pitchOffset
        )
    }
}
