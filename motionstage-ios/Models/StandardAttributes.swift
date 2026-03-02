enum StandardAttributes {
    static let motionPosition = "motion.position"
    static let motionRotation = "motion.rotation"
    static let motionVelocity = "motion.velocity"
    static let cameraFocalLength = "camera.focal_length"
    static let cameraFocusDistance = "camera.focus_distance"
    static let cameraAperture = "camera.aperture"

    static let all: [String] = [
        motionPosition,
        motionRotation,
        motionVelocity,
        cameraFocalLength,
        cameraFocusDistance,
        cameraAperture,
    ]
}
