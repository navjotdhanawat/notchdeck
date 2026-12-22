import AppKit
import NotchCore

/// Sends made-up input to one deck, the way AppKit would. For the self-test only.
public struct DeckInput {
    public enum Key {
        case left, right, escape, space, delete, enter, digit(Int), letter(String)
        var code: UInt16 {
            switch self { case .left: 123; case .right: 124; case .escape: 53; case .space: 49; case .delete: 51; case .enter: 36; case .letter("z"): 6; default: 0 }
        }
        var characters: String {
            switch self {
            case .digit(let number): "\(number)"
            case .letter(let letter): letter
            case .space: " "
            case .enter: "\r"
            case .delete: "\u{7F}"
            case .left: "\u{F702}"
            case .right: "\u{F703}"
            case .escape: "\u{1B}"
            }
        }
    }

    private let deck: DeckController
    public init(deck: DeckController) { self.deck = deck }

    public var screenFrame: NSRect { deck.screenFrame }
    public var hoveredZone: DropZone.ID? { deck.model.hoveredZone }

    public func pointer(inside: Bool) { deck.container.pointerChanged(inside) }

    /// The way a real pointer arrives: points from the middle of the display, and down from its top edge.
    public func pointer(x: CGFloat, fromTop y: CGFloat) {
        deck.container.pointerMoved(to: NSPoint(x: deck.panel.frame.width / 2 + x, y: deck.panel.frame.height - y))
    }

    public func press(_ key: Key, _ modifiers: NSEvent.ModifierFlags = []) {
        var flags = modifiers
        // A real keyboard adds these to arrow keys.
        if key.code == 123 || key.code == 124 { flags.formUnion([.numericPad, .function]) }
        deck.panel.sendEvent(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: deck.panel.windowNumber,
            context: nil, characters: key.characters, charactersIgnoringModifiers: key.characters, isARepeat: false,
            keyCode: key.code)!)
    }

    /// One two-finger swipe in small steps. Negative goes to the next page.
    public func swipe(_ distance: Int32) {
        let steps: Int32 = 6
        scroll(x: distance / steps, y: 0, phase: 1)
        for _ in 1..<steps { scroll(x: distance / steps, y: 0, phase: 2) }
        scroll(x: 0, y: 0, phase: 4)
    }

    public func swipeDown() {
        // Which sign means down depends on the owner's natural scrolling setting.
        scroll(x: 0, y: -30, phase: 1)
        if deck.model.phase == .closed { scroll(x: 0, y: 30, phase: 1) }
    }

    /// A click `x` from the left edge of a full-width (640 pt) deck and `fromTop` below the top of
    /// the screen. Narrower pages sit in the middle.
    public func click(at x: CGFloat, fromTop: CGFloat) {
        let point = NSPoint(x: x + DeckLayout.margin, y: deck.panel.frame.height - fromTop)
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            deck.panel.sendEvent(NSEvent.mouseEvent(
                with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: deck.panel.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!)
        }
    }

    /// Real key presses into whatever has the keyboard.
    public func type(_ text: String) { for letter in text { press(.letter(String(letter))) } }

    public func focusFirstField() {
        func field(in view: NSView) -> NSTextField? {
            (view as? NSTextField) ?? view.subviews.lazy.compactMap { field(in: $0) }.first
        }
        if let field = field(in: deck.container) { deck.panel.makeFirstResponder(field) }
    }

    /// `x` is measured from the left edge of the open deck.
    public func drag(to x: CGFloat) -> Bool { deck.container.dragMoved(point(x)) }
    public func drop(_ urls: [URL], at x: CGFloat) -> Bool { deck.container.dropped(urls, point(x)) }

    private func point(_ x: CGFloat) -> NSPoint { NSPoint(x: x + DeckLayout.margin, y: 80) }

    private func scroll(x: Int32, y: Int32, phase: Int64) {
        let event = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: y, wheel2: x, wheel3: 0)!
        event.setIntegerValueField(.scrollWheelEventScrollPhase, value: phase)
        deck.panel.sendEvent(NSEvent(cgEvent: event)!)
    }
}
