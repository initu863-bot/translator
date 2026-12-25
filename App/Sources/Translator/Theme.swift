import SwiftUI
import TranslatorCore

enum Theme {
    static let ink = color(0x1B1D20, 0xF2F1EF)
    static let secondary = color(0x5C6168, 0xA9ADB4)
    static let line = color(0xE3E5E8, 0x36383D)
    static let edge = color(0xC3C7CC, 0x404349)
    static let window = color(0xFFFFFF, 0x1F2023)
    static let hover = color(0xEFF0F2, 0x2E3034)
    static let switchOn = color(0x3A3D42, 0x7A7F87)

    static func accent(_ language: Language) -> Color {
        language == .indonesian ? color(0x97334F, 0xEDA6B9) : color(0x1C6078, 0x8ECADD)
    }

    /// The band behind a translation into this language.
    static func band(_ language: Language) -> Color {
        language == .indonesian ? color(0xF9EDF0, 0x38262C) : color(0xE7F1F4, 0x20313A)
    }

    static let width: CGFloat = 400
    static let margin: CGFloat = 24

    private static func color(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            let hex = isDark ? dark : light
            return NSColor(
                srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
                green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255,
                alpha: 1)
        })
    }
}

/// Sans is for what you type and press. Serif is for what you get back.
enum Typeface: String, CaseIterable {
    case sans = "AlegreyaSans-Regular"
    case sansMedium = "AlegreyaSans-Medium"
    case sansBold = "AlegreyaSans-Bold"
    case serif = "Alegreya-Regular"
    case serifItalic = "Alegreya-Italic"
    case serifMedium = "Alegreya-Medium"
    case serifBold = "Alegreya-Bold"

    func callAsFunction(_ size: CGFloat) -> Font { .custom(rawValue, fixedSize: size) }
}
