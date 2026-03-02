import simd

struct MotionSample: Sendable {
    let position: SIMD3<Float>
    let rotation: simd_quatf
    let velocity: SIMD3<Float>
    let timestamp: Double

    static let zero = MotionSample(
        position: .zero,
        rotation: simd_quatf(ix: 0, iy: 0, iz: 0, r: 1),
        velocity: .zero,
        timestamp: 0
    )
}
