import AppKit
import NotchCore
import NotchDesign
import Observation

/// The light a running card asks for, on the display where it began.
///
/// It has a window of its own under the deck. The deck's window takes clicks wherever something is drawn, so a
/// glow in it would block the menu bar. This one lets every click through.
@Observable
final class NotchLighting {
    @ObservationIgnored private(set) var window: NSPanel?
    @ObservationIgnored private let view = LightView()
    @ObservationIgnored private let registry: CardRegistry
    @ObservationIgnored private let space: any WindowSpace
    @ObservationIgnored private var follower: Task<Void, Never>?
    @ObservationIgnored private var hiding: Task<Void, Never>?
    @ObservationIgnored private var shown: Shown?
    @ObservationIgnored private let current: () -> DeckController?
    private var deck: DeckController?

    private struct Shown: Equatable {
        let light: NotchLight
        let look: DeckModel.Look
        let frame: NSRect
        let moves: Bool
    }

    init(registry: CardRegistry, space: any WindowSpace, current: @escaping () -> DeckController?) {
        self.registry = registry
        self.space = space
        self.current = current
    }

    var light: NotchLight? { view.light }

    func start() {
        let changes = Observations { [weak self] in
            (self?.registry.light, self?.deck?.model.look, self?.deck?.model.forceReduceMotion)
        }
        follower = Task { [weak self] in
            for await _ in changes { self?.update() }
        }
    }

    func stop() {
        follower?.cancel()
        hiding?.cancel()
        view.show(nil, notch: .zero, shape: TrayShape(flare: 0, corner: 0), moves: false)
        window?.orderOut(nil)
        window = nil
        shown = nil
        deck = nil
    }

    /// Displays came or went, or a drawn notch hid for a full-screen app.
    func decksChanged(_ decks: [DeckController]) {
        if let deck, !decks.contains(where: { $0 === deck }) { self.deck = nil }
        update()
    }

    /// For a test: how often anything changed.
    @ObservationIgnored private(set) var updates = 0

    private func update() {
        guard follower != nil else { return }
        updates += 1
        guard let light = registry.light else {
            // Setting it always counts as a change, which would call this again without end.
            if deck != nil { deck = nil }
            return show(nil, on: nil)
        }
        let on = deck ?? current()
        if deck !== on { deck = on }
        // The open deck says it all, and a glow behind it would only be in the way.
        guard let on, on.panel.isVisible, !on.model.look.isLarge else { return show(nil, on: nil) }
        show(light, on: on)
    }

    private func show(_ light: NotchLight?, on deck: DeckController?) {
        guard let light, let deck else {
            guard shown != nil else { return }
            shown = nil
            view.show(nil, notch: .zero, shape: TrayShape(flare: 0, corner: 0), moves: false)
            hiding = Task { [weak self] in
                try? await Task.sleep(for: .seconds(Motion.lightFade))
                if !Task.isCancelled { self?.window?.orderOut(nil) }
            }
            return
        }
        let look = deck.model.look
        let next = Shown(light: light, look: look, frame: Self.frame(of: light.effect, look: look, on: deck),
                         moves: !(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion || deck.model.forceReduceMotion))
        guard next != shown else { return }
        shown = next
        hiding?.cancel()
        let window = window ?? make()
        self.window = window
        window.level = NSWindow.Level(rawValue: deck.panel.level.rawValue - 1)
        window.setFrame(next.frame, display: true)
        window.orderFrontRegardless()
        space.hold(window)
        let outline = DeckOutline(look: look)
        var notch = deck.model.size(of: look)
        notch.width += outline.flare * 2
        view.show(light, notch: notch, shape: outline.outline, moves: next.moves)
    }

    static func frame(of effect: LightEffect, look: DeckModel.Look, on deck: DeckController) -> NSRect {
        if effect == .screenEdge { return deck.screenFrame }
        let notch = deck.frame(for: look), room = DeckLayout.lightRoom
        return NSRect(x: notch.minX - room, y: notch.minY - room, width: notch.width + room * 2, height: notch.height + room)
    }

    private func make() -> NSPanel {
        let panel = LightPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.hidesOnDeactivate = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .none
        // The live info beside it says the same.
        panel.setAccessibilityElement(false)
        panel.contentView = view
        return panel
    }
}

private final class LightPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    /// AppKit would otherwise push it below the menu bar.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}
