import SwiftUI

extension Color {
    // Base surfaces — deep blacks with cool blue undertone (ARRI monitor aesthetic)
    static let msBackground = Color(red: 0.04, green: 0.04, blue: 0.055)
    static let msSurface = Color(red: 0.07, green: 0.07, blue: 0.10)
    static let msSurfaceElevated = Color(red: 0.10, green: 0.10, blue: 0.14)
    static let msGridLine = Color(red: 0.14, green: 0.14, blue: 0.19)

    // Text hierarchy
    static let msHUD = Color(red: 0.75, green: 0.75, blue: 0.82)
    static let msHUDBright = Color(red: 0.91, green: 0.91, blue: 0.96)
    static let msHUDDim = Color(red: 0.44, green: 0.44, blue: 0.50)
    static let msHUDMuted = Color(red: 0.25, green: 0.25, blue: 0.31)

    // Status
    static let msRecording = Color(red: 0.88, green: 0.12, blue: 0.12)
    static let msLive = Color(red: 0.12, green: 0.44, blue: 0.88)
    static let msConnected = Color(red: 0.19, green: 0.69, blue: 0.38)
    static let msWarning = Color(red: 0.88, green: 0.63, blue: 0.12)

    // Accent — amber/brass for lens controls (skeuomorphic warmth)
    static let msAccent = Color(red: 0.82, green: 0.56, blue: 0.19)
    static let msLensRing = Color(red: 0.65, green: 0.45, blue: 0.12)
}
