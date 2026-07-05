import SwiftUI

extension Font {
    // Cinema HUD — primary instrument readout
    static let msHUD = Font.system(size: 11, weight: .medium, design: .monospaced)

    // Timecode — hero display, center screen
    static let msTimecode = Font.system(size: 26, weight: .bold, design: .monospaced)

    // Small label beneath status values
    static let msLabel = Font.system(size: 8, weight: .semibold, design: .default)

    // Status bar value (lens metadata, session ID)
    static let msStatusValue = Font.system(size: 13, weight: .semibold, design: .monospaced)

    // Status bar label (tiny, all-caps, tracked)
    static let msStatusLabel = Font.system(size: 7, weight: .bold, design: .default)

    // Position/velocity readout
    static let msReadout = Font.system(size: 12, weight: .medium, design: .monospaced)

    // Button/control labels
    static let msControlLabel = Font.system(size: 9, weight: .bold, design: .default)
}
