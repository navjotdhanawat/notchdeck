import AppKit
import NotchCore
import NotchDesign
import SwiftUI

/// Opens, closes and sizes the deck on one display.
public final class DeckController {
    public let model: DeckModel
    public let panel = DeckPanel()
    let container: DeckContainer
    let screenFrame: NSRect
    let displayID: CGDirectDisplayID

    private var pending: Task<Void, Never>?
    private var follower: Task<Void, Never>?
    private var shrinking: Task<Void, Never>?
    private var clickMonitor: Any?
    private var menuObservers: [any NSObjectProtocol] = []
    private var menuIsOpen = false
    private var pointerInside = false
    private var swipe: CGFloat = 0
    private var swiped = false
    private var openedByShortcut = false
    private let followsPointer: Bool
    /// Why the deck last closed, for the self-test.
    public private(set) var closeReason = ""

    init(screen: NSScreen, registry: CardRegistry, space: any WindowSpace, followsPointer: Bool = true) {
        screenFrame = screen.frame
        displayID = screen.displayID
        self.followsPointer = followsPointer
        let model = DeckModel(registry: registry, geometry: NotchGeometry(screen: screen))
        self.model = model
        container = DeckContainer(content: DeckView(model: model))
        panel.contentView = container
        // Never set to false: that alone makes the clear part of the window take clicks meant for what is under it.
        if !followsPointer { panel.ignoresMouseEvents = true }

        panel.handleEvent = { [weak self] in self?.handle($0) ?? false }
        container.pointerChanged = { [weak self] in self?.pointer(inside: $0) }
        container.isOverDeck = { [weak self] point in
            guard let self else { return false }
            return model.reach.contains(CGPoint(x: point.x - panel.frame.width / 2, y: panel.frame.height - point.y))
        }
        container.dragMoved = { [weak self] in self?.dragMoved(to: $0) ?? false }
        container.dragEnded = { [weak self] in self?.dragEnded() }
        container.dropped = { [weak self] in self?.dropped($0, at: $1) ?? false }

        model.close = CloseDeckAction(for: self) { [weak self] in self?.close("the card is done") }
        panel.setFrame(frame(for: model.look), display: true)
        panel.orderFrontRegardless()
        space.hold(panel)
        // Live info comes and goes while the deck is closed.
        let looks = Observations { [weak model] in model?.look ?? .idle }
        follower = Task { [weak self] in
            for await look in looks { self?.follow(look) }
        }
        watchMenus()
    }

    /// Takes the deck off its display for good.
    func remove() {
        pending?.cancel()
        follower?.cancel()
        shrinking?.cancel()
        stopWatchingClicks()
        menuObservers.forEach(NotificationCenter.default.removeObserver)
        menuObservers = []
        panel.orderOut(nil)
        panel.contentView = nil
    }

    // MARK: Opening and closing

    public func open(_ page: DeckPage? = nil, byShortcut: Bool = false) {
        pending?.cancel()
        var page = page
        if model.phase != .open {
            if page == nil, let card = model.registry.liveCard, card.live?.opensPage == true { page = .card(card.id) }
            panel.setFrame(openFrame, display: true)
            startWatchingClicks()
            model.phase = .open
            if page == nil { model.announcePage(byShortcut: byShortcut) }
        }
        openedByShortcut = byShortcut
        // First the keyboard, so a card can put it in a field.
        if byShortcut { panel.makeKey() }
        if let page { model.show(page, byShortcut: byShortcut) }
    }

    public func close(_ reason: String) {
        pending?.cancel()
        guard model.phase != .closed else { return }
        closeReason = reason
        stopWatchingClicks()
        model.phase = .closed
        model.hoveredZone = nil
        openedByShortcut = false
        container.pointerMoved(to: followsPointer ? panel.mouseLocationOutsideOfEventStream : nil)
        for card in model.registry.runningCards { card.deckClosed() }
        if panel.isKeyWindow {
            // Hands the keyboard back to the app in front.
            panel.orderOut(nil)
            panel.orderFrontRegardless()
        }
    }

    private func pointer(inside: Bool) {
        pointerInside = inside
        if inside {
            pending?.cancel()
            // The row under the camera comes to the pointer by itself. That is not a hover.
            guard model.phase == .closed, model.look != .below else { return }
            pending = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(150))
                guard !Task.isCancelled, let self else { return }
                open()
            }
        } else {
            scheduleClose(after: .milliseconds(350))
        }
    }

    private func scheduleClose(after delay: Duration) {
        pending?.cancel()
        pending = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled, let self, !menuIsOpen, !isEditing else { return }
            close("pointer or drag left")
        }
    }

    /// Someone is typing in the deck, so it stays until Escape or a click elsewhere.
    private var isEditing: Bool { panel.isKeyWindow && panel.firstResponder is NSTextView }

    // MARK: What closes it from outside

    private func startWatchingClicks() {
        guard followsPointer, clickMonitor == nil else { return }
        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { self?.close("click elsewhere") }
        }
    }

    private func stopWatchingClicks() {
        if let clickMonitor { NSEvent.removeMonitor(clickMonitor) }
        clickMonitor = nil
    }

    /// A context menu reaches past the deck, so the deck waits for it.
    private func watchMenus() {
        for (name, open) in [(NSMenu.didBeginTrackingNotification, true), (NSMenu.didEndTrackingNotification, false)] {
            menuObservers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.menuChanged(isOpen: open) }
            })
        }
    }

    private func menuChanged(isOpen: Bool) {
        menuIsOpen = isOpen
        if !isOpen, !pointerInside, model.phase == .open, !openedByShortcut { scheduleClose(after: .milliseconds(350)) }
    }

    /// The deck was opened with a shortcut and another app took the keyboard.
    func keyWindowChanged() {
        guard openedByShortcut, model.phase == .open, !panel.isKeyWindow, NSApp.keyWindow == nil else { return }
        close("another app took the keyboard")
    }

    // MARK: File drag

    private func dragMoved(to point: NSPoint) -> Bool {
        guard !model.dropZones.isEmpty else { return false }
        pending?.cancel()
        if model.phase != .dropping {
            panel.setFrame(openFrame, display: true)
            model.phase = .dropping
        }
        let zone = zone(at: point)
        if model.hoveredZone != zone { model.hoveredZone = zone }
        return true
    }

    private func dragEnded() {
        if model.phase == .dropping { scheduleClose(after: .milliseconds(250)) }
    }

    private func dropped(_ urls: [URL], at point: NSPoint) -> Bool {
        guard let receiver = model.registry.fileReceiver, let zone = zone(at: point), !urls.isEmpty else {
            scheduleClose(after: .milliseconds(250))
            return false
        }
        model.hoveredZone = nil
        startWatchingClicks()
        model.phase = .open
        model.show(.card(receiver.id))
        receiver.drop(urls, on: zone)
        return true
    }

    private func zone(at point: NSPoint) -> DropZone.ID? {
        DropZoneLayout.zone(at: point.x - (panel.frame.width - DeckLayout.width) / 2, in: model.dropZones)
    }

    // MARK: Swipes and keys

    private func handle(_ event: NSEvent) -> Bool {
        switch event.type {
        case .leftMouseDown:
            if model.phase == .closed { open() }
            if !panel.isKeyWindow { panel.makeKey() }
            return false
        case .scrollWheel: return scroll(event)
        case .keyDown: return key(event)
        default: return false
        }
    }

    /// One swipe moves one page, however long it is.
    private func scroll(_ event: NSEvent) -> Bool {
        if event.phase == .began { swipe = 0; swiped = false }
        if model.phase == .closed {
            // Swiping down on the notch opens it, with natural scrolling on or off.
            let down = event.isDirectionInvertedFromDevice ? event.scrollingDeltaY : -event.scrollingDeltaY
            if down > 4 { swiped = true; open() }
            return true
        }
        guard model.phase == .open else { return false }
        guard event.momentumPhase == [], !swiped,
              abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY) else { return false }
        swipe += event.scrollingDeltaX
        if abs(swipe) > 30 {
            swiped = true
            model.step(swipe < 0 ? 1 : -1)
        }
        return true
    }

    private func key(_ event: NSEvent) -> Bool {
        guard model.phase == .open else { return false }
        // Arrow keys always carry these two.
        let held = event.modifierFlags.intersection(.deviceIndependentFlagsMask).subtracting([.numericPad, .function, .capsLock])
        if held == .command, let number = Int(event.charactersIgnoringModifiers ?? ""), (1...9).contains(number) {
            model.show(number: number)
            return true
        }
        if held == .command, event.charactersIgnoringModifiers == "," {
            model.showSettings()
            return true
        }
        guard held.isEmpty else { return false }
        switch event.keyCode {
        case 53: close("Escape"); return true
        case 123 where !isEditing: model.step(-1); return true
        case 124 where !isEditing: model.step(1); return true
        default: return false
        }
    }

    // MARK: Window size

    /// Grows at once and shrinks after the closing animation, so the window never covers
    /// the menu bar beside a closed notch for longer than it has to.
    private func follow(_ look: DeckModel.Look) {
        // Closed, opened and closed again: the first wait must not cut off the second animation.
        shrinking?.cancel()
        let target = frame(for: look)
        guard panel.frame != target else { return }
        guard case .closed = model.phase else { return panel.setFrame(target, display: true) }
        let room = DeckLayout.bounce
        let roomy = NSRect(x: target.minX - room, y: target.minY - room, width: target.width + room * 2, height: target.height + room)
        panel.setFrame(panel.frame.union(roomy), display: true)
        shrinking = Task { [weak self] in
            try? await Task.sleep(for: Motion.closeDuration)
            guard !Task.isCancelled, let self, model.look == look else { return }
            panel.setFrame(self.frame(for: look), display: true)
        }
    }

    public var closedFrame: NSRect { frame(for: model.phase == .closed ? model.look : .idle) }
    var openFrame: NSRect { frame(for: .dropping) }

    func frame(for look: DeckModel.Look) -> NSRect {
        var size: CGSize
        switch look {
        case .open, .dropping:
            size = CGSize(width: DeckLayout.width + DeckLayout.margin * 2,
                          height: DeckLayout.maxHeight + DeckLayout.pillGap + DeckLayout.pillHeight + DeckLayout.margin)
        case .idle, .beside, .below:
            size = model.size(of: look)
            size.width += DeckOutline.flare(look: look) * 2
        }
        let width = size.width.rounded(.up), height = size.height
        return NSRect(x: (screenFrame.midX - width / 2).rounded(), y: screenFrame.maxY - height, width: width, height: height)
    }
}

extension NSScreen {
    var displayID: CGDirectDisplayID {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }
}
