import Foundation
import SwiftUI

/// Which lens parameter the ring control is adjusting.
enum LensParameter: Equatable, CaseIterable, Hashable {
    case focalLength
    case focusDistance
    case aperture

    var label: String {
        switch self {
        case .focalLength: "LENS"
        case .focusDistance: "FOCUS"
        case .aperture: "IRIS"
        }
    }

    /// Distinctive tint color for this lens parameter's ring and HUD cell.
    var color: Color {
        switch self {
        case .focalLength: Color(red: 0.45, green: 0.65, blue: 0.88) // steel blue
        case .focusDistance: Color(red: 0.82, green: 0.56, blue: 0.19) // amber
        case .aperture: Color(red: 0.40, green: 0.75, blue: 0.55) // emerald
        }
    }

    /// Absolute tolerance for mark collision detection.
    var markTolerance: Float {
        switch self {
        case .focalLength: 1.0
        case .focusDistance: 0.05
        case .aperture: 0.1
        }
    }

    var range: ClosedRange<Float> {
        switch self {
        case .focalLength: 12...200
        case .focusDistance: 0.1...100
        case .aperture: 1.0...22
        }
    }

    var logarithmic: Bool {
        switch self {
        case .focusDistance: true
        default: false
        }
    }

    /// Standard cinema markings for the ring.
    var markings: [(Float, String)] {
        switch self {
        case .focalLength:
            [(12, "12"), (14, "14"), (18, "18"), (21, "21"), (24, "24"),
             (28, "28"), (35, "35"), (40, "40"), (50, "50"), (65, "65"),
             (75, "75"), (85, "85"), (100, "100"), (135, "135"), (200, "200")]
        case .focusDistance:
            [(0.3, ".3"), (0.5, ".5"), (0.7, ".7"), (1, "1"), (1.5, "1.5"),
             (2, "2"), (3, "3"), (5, "5"), (7, "7"), (10, "10"),
             (20, "20"), (50, "50"), (100, "∞")]
        case .aperture:
            [(1.0, "1"), (1.4, "1.4"), (2, "2"), (2.8, "2.8"), (4, "4"),
             (5.6, "5.6"), (8, "8"), (11, "11"), (16, "16"), (22, "22")]
        }
    }

    /// Intermediate tick values between major markings (unlabeled).
    var minorMarkings: [Float] {
        switch self {
        case .focalLength:
            [16, 20, 25, 30, 32, 45, 55, 60, 70, 80, 90, 110, 120, 150, 175]
        case .focusDistance:
            [0.2, 0.4, 0.6, 0.8, 0.9, 1.2, 1.7, 2.5, 4, 6, 8, 12, 15, 30, 70]
        case .aperture:
            [1.2, 1.8, 2.4, 3.5, 4.8, 6.7, 9.5, 13, 19]
        }
    }

    func formatValue(_ value: Float) -> String {
        switch self {
        case .focalLength: String(format: "%.0fmm", value)
        case .focusDistance: value >= 100 ? "∞" : value >= 10 ? String(format: "%.0fm", value) : String(format: "%.1fm", value)
        case .aperture: String(format: "f/%.1f", value)
        }
    }

    /// Normalize a value to 0...1 for ring positioning.
    func normalize(_ value: Float) -> Double {
        let v = max(min(value, range.upperBound), range.lowerBound)
        if logarithmic {
            let logMin = Double(log(range.lowerBound))
            let logMax = Double(log(range.upperBound))
            return (Double(log(v)) - logMin) / (logMax - logMin)
        } else {
            return Double(v - range.lowerBound) / Double(range.upperBound - range.lowerBound)
        }
    }

    /// Denormalize from 0...1 back to the value range.
    func denormalize(_ normalized: Double) -> Float {
        let clamped = max(min(normalized, 1), 0)
        if logarithmic {
            let logMin = Double(log(range.lowerBound))
            let logMax = Double(log(range.upperBound))
            return exp(Float(logMin + clamped * (logMax - logMin)))
        } else {
            return range.lowerBound + Float(clamped) * (range.upperBound - range.lowerBound)
        }
    }
}
