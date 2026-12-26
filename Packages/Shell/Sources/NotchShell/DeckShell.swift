import AppKit
import NotchCore
import NotchDesign

/// Keeps one deck on every display, or only on the built-in one, through plugging in, waking and full screen.
public final class DeckShell {
    public private(set) var decks: [DeckController] = []
    public var openSettings: (CardID?) -> Void = { _ in } { didSet { for deck in decks { deck.model.openSettings = openSettings } } }

    /// Whether displays that are plugged in get a deck too.
    public var showsOnExternalDisplays: Bool { didSet { if isRunning, showsOnExternalDisplays != oldValue { rebuild() } } }
    private var isRunning = false

    private let registry: CardRegistry
    private let look: NotchLook
    private let space: any WindowSpace
    private lazy var lighting = NotchLighting(registry: registry, look: look, space: space) { [weak self] in self?.currentDeck }
    /// The light's window and what it shows, for the self-test.
    public var lightWindow: NSWindow? { lighting.window.flatMap { $0.isVisible ? $0 : nil } }
    public var light: NotchLight? { lighting.light }
    public var petWindow: NSWindow? { lighting.pet.window }
    private var observers: [(NotificationCenter, any NSObjectProtocol)] = []

    /// The self-test turns `followsPointer` off, so whoever uses the Mac meanwhile does not disturb it.
    private let followsPointer: Bool

    public init(registry: CardRegistry, look: NotchLook = NotchLook(), showsOnExternalDisplays: Bool = true, followsPointer: Bool = true,
                space: any WindowSpace = SystemWindowSpace()) {
        self.showsOnExternalDisplays = showsOnExternalDisplays
        self.registry = registry
        self.look = look
        self.space = space
        self.followsPointer = followsPointer
    }

    public func start() {
        isRunning = true
        lighting.start()
        rebuild()
        let workspace = NSWorkspace.shared.notificationCenter
        observe(.default, NSApplication.didChangeScreenParametersNotification) { $0.rebuild() }
        observe(workspace, NSWorkspace.didWakeNotification) { $0.rebuild() }
        observe(workspace, NSWorkspace.activeSpaceDidChangeNotification) { $0.hideDrawnNotchesInFullScreen() }
        observe(.default, NSWindow.didResignKeyNotification) { shell in
            // Which window is key next is known only after this event.
            Task { for deck in shell.decks { deck.keyWindowChanged() } }
        }
        // Coming back from System Settings, a permission may have changed.
        observe(workspace, NSWorkspace.didDeactivateApplicationNotification) { $0.registry.recheckPermissions() }
    }

    public func stop() {
        isRunning = false
        lighting.stop()
        for (center, observer) in observers { center.removeObserver(observer) }
        observers = []
        for deck in decks { deck.remove() }
        decks = []
    }

    /// The deck on the display with the pointer.
    public var currentDeck: DeckController? {
        decks.first { NSMouseInRect(NSEvent.mouseLocation, $0.screenFrame, false) } ?? decks.first
    }

    /// The deck's shortcut. Pressing it again closes the deck.
    public func toggle() {
        guard let deck = currentDeck else { return }
        if deck.model.phase == .open { deck.close("shortcut") } else { deck.open(byShortcut: true) }
    }

    /// A card's own shortcut. It closes the deck when that card is already in front.
    public func toggle(_ id: CardID) {
        if registry.phase(of: id) == .running, registry.card(id)?.shortcutPressed() == true { return }
        guard let deck = currentDeck else { return }
        if deck.model.phase == .open, deck.model.page == .card(id) {
            deck.close("shortcut")
        } else {
            deck.open(.card(id), byShortcut: true)
        }
    }

    // MARK: Displays

    private func rebuild() {
        let screens = Self.shown(NSScreen.screens, onExternal: showsOnExternalDisplays) { CGDisplayIsBuiltin($0.displayID) != 0 }
        var kept: [DeckController] = []
        for screen in screens {
            if let deck = decks.first(where: { $0.displayID == screen.displayID && $0.screenFrame == screen.frame
                && $0.model.geometry == NotchGeometry(screen: screen) }) {
                deck.panel.orderFrontRegardless()
                kept.append(deck)
            } else {
                let deck = DeckController(screen: screen, registry: registry, space: space, followsPointer: followsPointer)
                deck.model.openSettings = openSettings
                kept.append(deck)
            }
        }
        for deck in decks where !kept.contains(where: { $0 === deck }) { deck.remove() }
        decks = kept
        hideDrawnNotchesInFullScreen()
    }

    /// With the lid closed, or on a Mac without a display of its own, there is no built-in one. The deck
    /// then stays on the main display, or it could not be reached at all.
    nonisolated static func shown<Display>(_ all: [Display], onExternal: Bool, isBuiltIn: (Display) -> Bool) -> [Display] {
        if onExternal { return all }
        let builtIn = all.filter(isBuiltIn)
        return builtIn.isEmpty ? Array(all.prefix(1)) : builtIn
    }

    /// A real notch is always there. A drawn one would lie over a film, so it hides.
    private func hideDrawnNotchesInFullScreen() {
        let drawn = decks.filter { !$0.model.geometry.hasNotch }
        defer { lighting.decksChanged(decks) }
        guard !drawn.isEmpty else { return }
        let windows = FullScreen.windowFrames()
        for deck in drawn {
            if FullScreen.covers(CGDisplayBounds(deck.displayID), windows: windows) {
                deck.close("full screen")
                deck.panel.orderOut(nil)
            } else {
                deck.panel.orderFrontRegardless()
            }
        }
    }

    private func observe(_ center: NotificationCenter, _ name: Notification.Name, _ handle: @escaping @MainActor @Sendable (DeckShell) -> Void) {
        observers.append((center, center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { if let self { handle(self) } }
        }))
    }
}

nonisolated enum FullScreen {
    /// Frames of ordinary windows on screen now, in display coordinates. Needs no permission.
    static func windowFrames() -> [CGRect] {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[CFString: Any]] ?? []
        return list.compactMap { window in
            guard window[kCGWindowLayer] as? Int == 0, let bounds = window[kCGWindowBounds] else { return nil }
            return CGRect(dictionaryRepresentation: bounds as! CFDictionary)
        }
    }

    static func covers(_ display: CGRect, windows: [CGRect]) -> Bool { windows.contains(display) }
}
