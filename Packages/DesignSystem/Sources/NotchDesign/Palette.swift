import SwiftUI

/// A color with known components, so contrast can be tested and tints can be mixed.
public nonisolated struct Swatch: Hashable, Sendable {
    public let red, green, blue: Double

    public init(_ hex: UInt32) {
        red = Double((hex >> 16) & 0xFF) / 255
        green = Double((hex >> 8) & 0xFF) / 255
        blue = Double(hex & 0xFF) / 255
    }

    private init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    public var color: Color { Color(.sRGB, red: red, green: green, blue: blue) }

    /// This color with `amount` (0 to 1) of `other` mixed in.
    public func mixed(with other: Swatch, amount: Double) -> Swatch {
        Swatch(
            red: red + (other.red - red) * amount,
            green: green + (other.green - green) * amount,
            blue: blue + (other.blue - blue) * amount
        )
    }

    /// WCAG contrast ratio, 1 to 21.
    public func contrast(with other: Swatch) -> Double {
        let lighter = max(luminance, other.luminance)
        let darker = min(luminance, other.luminance)
        return (lighter + 0.05) / (darker + 0.05)
    }

    private var luminance: Double {
        func linear(_ value: Double) -> Double {
            value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }
}

/// Surfaces and text. See DESIGN.md, Color.
public nonisolated enum Palette {
    public static let deck = Swatch(0x000000)
    public static let ink = Swatch(0xF5F0E6)
    public static let inkSoft = Swatch(0xABA499)
    public static let inkOnAccent = Swatch(0x17161A)
    public static let highlight = Accent.amber

    /// Opacity of `ink` laid over the deck for rows, tiles and round buttons.
    public static let wellOpacity = 0.10
    public static let wellStrongOpacity = 0.18

    public static var well: Color { ink.color.opacity(wellOpacity) }
    public static var wellStrong: Color { ink.color.opacity(wellStrongOpacity) }

    /// The small pictures in Settings: a display in the evening.
    public static let displayTop = Swatch(0x2B3350)
    public static let displayBottom = Swatch(0x55506F)
    /// The tile of a page in Settings that is no card.
    public static let plainTile = Swatch(0xA6A8AE)

    /// A warning in an ordinary window. Deep in light mode and bright in dark mode, so it stands out in both.
    public static let cautionOnLight = Swatch(0xB45309)
    public static let cautionOnDark = Accent.amber
    @MainActor public static let caution = Color(nsColor: NSColor(name: nil) {
        NSColor(($0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? cautionOnDark : cautionOnLight).color)
    })

    /// How black the glass stays wherever text can sit, so any wallpaper is fine behind it.
    public static let glassFloor = 0.92
    /// The clearer last few points along the bottom edge. No text goes there.
    public static let glassEdge = 0.72
}

/// One accent per card. See DESIGN.md, Color.
public nonisolated enum Accent {
    public static let amber = Swatch(0xF6B23C)
    public static let teal = Swatch(0x35C9B4)
    public static let coral = Swatch(0xFF7D66)
    public static let blue = Swatch(0x62A8FF)
    public static let lilac = Swatch(0xB9A3F5)
    public static let stone = Swatch(0xB9B1A4)
    public static let green = Swatch(0x7FD694)
    public static let rose = Swatch(0xF58FC0)

    public static let all = [amber, teal, coral, blue, lilac, stone, green, rose]
}
