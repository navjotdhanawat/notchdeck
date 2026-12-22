import AppKit
import SwiftUI

/// Floats over the menu bar and never activates the app.
public final class DeckPanel: NSPanel {
    var handleEvent: (NSEvent) -> Bool = { _ in false }

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isFloatingPanel = true
        level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        hidesOnDeactivate = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        title = "NotchDeck"
    }

    public override var canBecomeKey: Bool { true }
    public override var canBecomeMain: Bool { false }
    /// AppKit would otherwise push the panel below the menu bar.
    public override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

    public override func sendEvent(_ event: NSEvent) {
        if !handleEvent(event) { super.sendEvent(event) }
    }
}

/// Reports the pointer and file drags. Everything drawn lives in the hosted SwiftUI view.
final class DeckContainer: NSView {
    var pointerChanged: (Bool) -> Void = { _ in }
    /// The window is larger than the deck it shows, and the empty part does not count.
    var isOverDeck: (NSPoint) -> Bool = { _ in false }
    private var pointerIsInside = false
    /// Returns whether anything takes files.
    var dragMoved: (NSPoint) -> Bool = { _ in false }
    var dragEnded: () -> Void = {}
    var dropped: ([URL], NSPoint) -> Bool = { _, _ in false }

    init(content: some View) {
        super.init(frame: .zero)
        let host = NSHostingView(rootView: content)
        host.sizingOptions = []
        host.autoresizingMask = [.width, .height]
        host.frame = bounds
        addSubview(host)
        registerForDraggedTypes([.fileURL])
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
                                       owner: self))
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override func mouseEntered(with event: NSEvent) { if follows { pointerMoved(to: event.locationInWindow) } }
    override func mouseMoved(with event: NSEvent) { if follows { pointerMoved(to: event.locationInWindow) } }
    override func mouseExited(with event: NSEvent) { if follows { pointerMoved(to: nil) } }
    private var follows: Bool { window?.ignoresMouseEvents == false }

    func pointerMoved(to point: NSPoint?) {
        let inside = point.map(isOverDeck) ?? false
        guard inside != pointerIsInside else { return }
        pointerIsInside = inside
        pointerChanged(inside)
    }

    override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation { draggingUpdated(sender) }
    override func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation {
        // A file on its way out of the deck is not a drop.
        guard sender.draggingSource == nil, dragMoved(sender.draggingLocation) else { return [] }
        return .copy
    }
    override func draggingExited(_ sender: (any NSDraggingInfo)?) {
        if sender?.draggingSource == nil { dragEnded() }
    }
    override func draggingEnded(_ sender: any NSDraggingInfo) {
        if sender.draggingSource == nil { dragEnded() }
    }
    override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        let urls = sender.draggingPasteboard.readObjects(
            forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        return dropped(urls, sender.draggingLocation)
    }
}
