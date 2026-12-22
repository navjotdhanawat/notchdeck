import AppKit
import SwiftUI

/// Clicks, drags and the context menu of one file. AppKit, because only a real drag source
/// can promise "copy only". SwiftUI drags would let Finder move the original.
struct FileHandle: NSViewRepresentable {
    let card: FilesCard
    let file: KeptFile
    let focus: () -> Void

    func makeNSView(context: Context) -> FileHandleView { FileHandleView() }
    func updateNSView(_ view: FileHandleView, context: Context) {
        view.card = card
        view.file = file
        view.focus = focus
    }
}

final class FileHandleView: NSView, NSDraggingSource {
    /// Never `.move`: files leave the deck as copies, whatever the receiver would like.
    static let offered: NSDragOperation = .copy

    weak var card: FilesCard?
    var file: KeptFile?
    var focus: () -> Void = {}
    private var pressed: NSPoint?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    override func mouseDown(with event: NSEvent) {
        pressed = event.locationInWindow
        if event.clickCount == 2, let card, let file { card.previewer.open(card.dragged(from: file.id)) }
    }

    override func mouseUp(with event: NSEvent) {
        guard pressed != nil, let card, let file else { return }
        pressed = nil
        card.select(file.id, adding: !event.modifierFlags.isDisjoint(with: [.command, .shift]))
        focus()
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = pressed, let card, let file,
              hypot(event.locationInWindow.x - start.x, event.locationInWindow.y - start.y) > 4 else { return }
        pressed = nil
        let urls = card.dragged(from: file.id)
        guard !urls.isEmpty else { return }
        let items = urls.enumerated().map { index, url in
            let item = NSDraggingItem(pasteboardWriter: url as NSURL)
            let icon = NSWorkspace.shared.icon(forFile: url.path)
            let origin = NSPoint(x: bounds.midX - 24 + CGFloat(index) * 4, y: bounds.midY - 24 - CGFloat(index) * 4)
            item.setDraggingFrame(NSRect(origin: origin, size: NSSize(width: 48, height: 48)), contents: icon)
            return item
        }
        beginDraggingSession(with: items, event: event, source: self)
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation { Self.offered }
    func ignoreModifierKeys(for session: NSDraggingSession) -> Bool { true }

    override func menu(for event: NSEvent) -> NSMenu? {
        guard let card, let file else { return nil }
        if !card.selection.contains(file.id) { card.select(file.id, adding: false) }
        let menu = NSMenu()
        func add(_ title: String, _ action: Selector) {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = self
            menu.addItem(item)
        }
        if !card.dragged(from: file.id).isEmpty {
            add("Open", #selector(openFiles))
            add("Quick Look", #selector(previewFiles))
            add("Show in Finder", #selector(revealFiles))
            menu.addItem(.separator())
            add("AirDrop…", #selector(airDropFiles))
            add("Zip", #selector(zipFiles))
            menu.addItem(.separator())
        }
        add("Remove from Deck", #selector(removeFiles))
        return menu
    }

    private func withFiles(_ run: (FilesCard, [URL]) -> Void) {
        if let card, let file { run(card, card.dragged(from: file.id)) }
    }
    @objc private func openFiles() { withFiles { $0.previewer.open($1) } }
    @objc private func previewFiles() { withFiles { $0.previewer.preview($1) } }
    @objc private func revealFiles() { withFiles { $0.previewer.reveal($1) } }
    @objc private func airDropFiles() { withFiles { $0.airDrop($1) } }
    @objc private func zipFiles() { withFiles { $0.zip($1) } }
    @objc private func removeFiles() { if let card { card.remove(card.selection) } }
}
