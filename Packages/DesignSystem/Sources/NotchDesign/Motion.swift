import SwiftUI

/// Every animation in the app. With Reduce Motion each one becomes a plain fade.
public nonisolated struct Motion: Sendable {
    public let reduced: Bool
    public init(reduced: Bool) { self.reduced = reduced }

    /// How long to wait before the closed window may shrink.
    public static let closeDuration: Duration = .milliseconds(320)

    private static let fade = Animation.easeInOut(duration: 0.2)

    public var open: Animation { reduced ? Self.fade : .spring(response: 0.30, dampingFraction: 0.78) }
    public var close: Animation { reduced ? Self.fade : .spring(response: 0.22, dampingFraction: 1) }
    public var page: Animation { reduced ? Self.fade : .spring(response: 0.28, dampingFraction: 0.82) }
    public var hover: Animation { .easeOut(duration: 0.12) }
}
