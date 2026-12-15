import SwiftUI

/// Midnight Neon, from Orrery/index.html.
enum Theme {
    static let void = Color(hex: 0x0E0A1F)
    static let surface = Color(hex: 0x181230)
    static let ink = Color(hex: 0xF4F0FF)
    static let dim = Color(hex: 0xA79DCC)
    static let pink = Color(hex: 0xFF2E93)
    static let turquoise = Color(hex: 0x19E3D0)
    static let purple = Color(hex: 0x8B5CF6)
    static let orbit = Color(hex: 0x4A3A8C)
    static let zone = Color(hex: 0x19E3D0, opacity: 0x22 / 255)
    /// Buttons over the sky: a quiet purple tint, as the web's pill buttons.
    static let button = Color(hex: 0x8B5CF6, opacity: 0.15)
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB, red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, opacity: opacity)
    }
}
