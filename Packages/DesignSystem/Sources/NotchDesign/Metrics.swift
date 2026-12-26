import SwiftUI

/// Spacing on a 4 pt grid.
public nonisolated enum Space {
    public static let xs: CGFloat = 4
    public static let sm: CGFloat = 8
    public static let md: CGFloat = 12
    public static let lg: CGFloat = 16
    public static let xl: CGFloat = 20
    public static let xxl: CGFloat = 24
}

public nonisolated enum Radius {
    /// A key cap, 24 pt high.
    public static let key: CGFloat = 4
    public static let row: CGFloat = 8
    public static let tile: CGFloat = 14
    public static let deck: CGFloat = 32
}

public extension Font {
    static let deckTitle = Font.system(size: 13, weight: .semibold)
    static let deckHeadline = Font.system(size: 15, weight: .semibold)
    static let deckBody = Font.system(size: 13)
    static let deckCaption = Font.system(size: 11)
    static let deckCaptionStrong = Font.system(size: 11, weight: .medium)
    /// Times and counts.
    static let deckMono = Font.system(size: 11, design: .monospaced)
    static let deckMonoLarge = Font.system(size: 28, weight: .medium, design: .monospaced)
}
