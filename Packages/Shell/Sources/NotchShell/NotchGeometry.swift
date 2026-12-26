import AppKit

/// The size of the closed notch on one display.
public nonisolated struct NotchGeometry: Equatable, Sendable {
    public let width: CGFloat
    public let height: CGFloat
    public let hasNotch: Bool

    /// Drawn at the top edge of displays that have none.
    public static let drawn = NotchGeometry(width: 128, height: 28, hasNotch: false)

    public init(width: CGFloat, height: CGFloat, hasNotch: Bool) {
        self.width = width
        self.height = height
        self.hasNotch = hasNotch
    }

    /// - Parameters:
    ///   - left: the menu bar area left of the notch, `nil` when there is no notch.
    ///   - topInset: the height macOS keeps free for the notch.
    public init(screenWidth: CGFloat, left: CGRect?, right: CGRect?, topInset: CGFloat) {
        if let left, let right, topInset > 0, screenWidth > left.width + right.width {
            self.init(width: screenWidth - left.width - right.width, height: topInset, hasNotch: true)
        } else {
            self = .drawn
        }
    }

    @MainActor init(screen: NSScreen) {
        self.init(screenWidth: screen.frame.width, left: screen.auxiliaryTopLeftArea,
                  right: screen.auxiliaryTopRightArea, topInset: screen.safeAreaInsets.top)
    }
}

/// Fixed sizes of the open deck. See DESIGN.md, Layout.
nonisolated enum DeckLayout {
    static let width: CGFloat = 640
    static let maxHeight: CGFloat = 280
    /// Every ordinary page, so the page pill stays under the pointer.
    static let pageHeight: CGFloat = 216
    static let messageHeight: CGFloat = 136
    static let dropHeight: CGFloat = 200
    static let pillGap: CGFloat = 8
    static let pillHeight: CGFloat = 32
    static let wing: CGFloat = 36
    static let belowHeight: CGFloat = 44
    static let belowWidth: CGFloat = 260
    /// Room around the open deck for its bounce and its shadow.
    static let margin: CGFloat = 64
    /// Room around the closed notch while live info bounces in.
    static let bounce: CGFloat = 16
    /// Room around the closed notch for its light.
    static let lightRoom: CGFloat = 72
}
