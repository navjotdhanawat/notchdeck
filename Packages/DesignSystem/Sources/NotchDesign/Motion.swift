import SwiftUI

/// Every animation in the app. With Reduce Motion each one becomes a plain fade.
/// What moves is a spring that goes well past its place and swings back. What only changes color eases.
public nonisolated struct Motion: Sendable {
    public let reduced: Bool
    public init(reduced: Bool) { self.reduced = reduced }

    /// A lower damping ratio goes further. After a change here, the tests say whether the window still has room.
    public static let opening = Spring(response: 0.42, dampingRatio: 0.56)
    /// Goes half as far: a drawn notch gets smaller than it is for a moment, and must never vanish.
    public static let closing = Spring(response: 0.30, dampingRatio: 0.66)
    /// The closed notch making room for live info.
    public static let widening = Spring(response: 0.34, dampingRatio: 0.50)
    public static let paging = Spring(response: 0.38, dampingRatio: 0.52)
    /// Small things under the pointer: buttons, drop zones, the page pill.
    public static let pressing = Spring(response: 0.30, dampingRatio: 0.42)

    /// How long to wait before the closed window may shrink. Both `closing` and `widening` rest by then.
    public static let closeDuration: Duration = .milliseconds(520)

    /// How long the deck takes to come to rest. Then its lower edge turns to glass.
    public var openDuration: Duration { reduced ? .milliseconds(380) : .milliseconds(700) }
    static let clearing = Animation.easeOut(duration: 0.25)

    /// How long the light around the notch takes to come, change and go, in seconds.
    public static let lightFade = 0.35

    /// The pet behind the notch: coming out, slipping back in, and turning its eyes.
    public static let petMoving = Spring(response: 0.48, dampingRatio: 0.5)
    public static let petLeaving = Spring(response: 0.32, dampingRatio: 0.85)
    public static let petLooking = Spring(response: 0.4, dampingRatio: 0.75)

    private static let fade = Animation.easeInOut(duration: 0.2)

    public var open: Animation { reduced ? Self.fade : .spring(Self.opening) }
    public var close: Animation { reduced ? Self.fade : .spring(Self.closing) }
    public var live: Animation { reduced ? Self.fade : .spring(Self.widening) }
    public var page: Animation { reduced ? Self.fade : .spring(Self.paging) }
    /// What a card swaps while its page changes size. Not a spring: a view on its way out lives until its animation
    /// rests, and an old text field would take the next key press.
    public var swap: Animation { Self.fade }
    /// The page pill drops out of the deck while the deck springs back. Any earlier and it shows on top of the deck.
    /// A wait of its own, not a delay of the animation: that one keeps running when the deck closes meanwhile.
    public var pillWait: Duration { reduced ? .zero : .milliseconds(300) }
    public var pill: Animation { reduced ? Self.fade : .spring(Self.pressing) }
    public var press: Animation { reduced ? Self.fade : .spring(Self.pressing) }
    public var hover: Animation { .easeOut(duration: 0.12) }
}
