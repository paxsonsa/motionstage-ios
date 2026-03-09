import simd
import SwiftUI

/// High-performance infinite grid view using Metal shaders
struct MotionGridView_Metal: View {
    let sample: MotionSample?

    private let gridSpacing: Float = 40
    private let lineWidth: Float = 0.5
    
    // Scale factors for translation and rotation
    private let translationScale: Float = 150
    private let rotationScale: Float = 120

    var body: some View {
        TimelineView(.animation) { _ in
            Rectangle()
                .visualEffect { content, proxy in
                    content
                        .colorEffect(
                            ShaderLibrary.infiniteGrid(
                                .float2(gridOffset(from: sample)),
                                .float(gridSpacing),
                                .float(lineWidth),
                                .color(.msGridLine),
                                .color(.clear)
                            )
                        )
                }
                .ignoresSafeArea()
        }
    }

    private func gridOffset(from sample: MotionSample?) -> SIMD2<Float> {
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
        let translationX = sample.position.x * translationScale
        let translationY = sample.position.y * translationScale
        
        // Rotation offsets
        let yawOffset = yaw * rotationScale
        let pitchOffset = pitch * rotationScale
        let rollOffset = roll * rotationScale
        
        // Combine translation and rotation
        // X-axis: affected by left/right translation, yaw, and roll
        // Y-axis: affected by up/down translation and pitch
        return SIMD2<Float>(
            -translationX - yawOffset - rollOffset,
            -translationY - pitchOffset
        )
    }
}

#Preview {
    MotionGridView_Metal(sample: .zero)
}
