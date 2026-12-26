import AppKit
import NotchCore
import NotchDesign
import NotchServices
import SwiftUI

@Observable
public final class ClipboardCard: NotchCard {
    public let id: CardID = "clipboard"
    public let title = "Clipboard"
    public let summary = "Keeps the last 200 things you copied, on this Mac only."
    public let icon = "doc.on.clipboard.fill"
    public let accent = Accent.teal.color
    public let requiredPermissions: [any Permission]
    public let shortcut: CardShortcut? = CardShortcut(keyCode: 9, key: "V")
    public var pageSize: CGSize { CGSize(width: 640, height: history.clips.isEmpty ? 136 : 216) }

    private(set) var history = ClipHistory()
    private(set) var excluded = ClipFilter.defaultExcluded
    var query = ""
    var kind: ClipKind?
    /// Shown on its tile for a moment.
    private(set) var copied: Clip.ID?
    private(set) var problem: String?
    /// The shortcut opened the page, so the search field takes the keyboard.
    var wantsSearch = false
    /// What Clear and Remove took out, until the deck closes.
    private(set) var beforeRemoval: ClipHistory?
    private(set) var thumbnails: [Clip.ID: CGImage] = [:]

    var results: [Clip] { history.matching(query, kind: kind) }

    private nonisolated struct Saved: Codable, Sendable {
        var history: ClipHistory
        var excluded: [SourceApp]
    }

    private let store: VersionedStore<Saved>
    private let images: ImageFiles
    private let board: any PasteboardAccess
    private let interval: TimeInterval
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var lastCount = 0
    @ObservationIgnored private var lastFront: SourceApp?
    @ObservationIgnored private var saving: Task<Void, Never>?
    @ObservationIgnored private var feedback: Task<Void, Never>?
    @ObservationIgnored private var loading: Set<Clip.ID> = []

    public init(storage: URL, pasteboard: any PasteboardAccess, permission: (any Permission)?, interval: TimeInterval = 0.5) {
        store = VersionedStore(name: "clipboard", in: storage, version: 1)
        images = ImageFiles(folder: storage.appending(path: "Clipboard Images"))
        board = pasteboard
        requiredPermissions = permission.map { [$0] } ?? []
        self.interval = interval
    }

    // MARK: Lifecycle

    public func start() async throws {
        let store = store, images = images
        let loaded = try await Task.detached {
            let loaded = try store.load()
            // Image files nobody refers to are left over from a crash.
            if case .payload(let saved) = loaded { images.keepOnly(Set(saved.history.clips.map(\.id))) }
            return loaded
        }.value
        try Task.checkCancellation()
        if let saved = loaded.value {
            history = saved.history
            excluded = saved.excluded
        }
        if case .setAside = loaded { problem = "The old history was unreadable" }
        // What was copied before the card was turned on is not its business.
        lastCount = board.changeCount
        lastFront = board.frontApp
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.look() }
        }
        timer.tolerance = interval / 2
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    public func stop() {
        timer?.invalidate()
        timer = nil
        feedback?.cancel()
        forgetRemoved()
        if saving != nil { saveNow() }
        history = ClipHistory()
        excluded = ClipFilter.defaultExcluded
        thumbnails = [:]
        query = ""; kind = nil; problem = nil; copied = nil; wantsSearch = false
    }

    public func pageAppeared(byShortcut: Bool) { if byShortcut { wantsSearch = true } }

    public func deckClosed() {
        forgetRemoved()
        query = ""; kind = nil; copied = nil; wantsSearch = false
        thumbnails = [:]
    }

    // MARK: Watching

    /// Compares one number. Contents are read only after a change that passed the filter.
    func look() {
        let front = board.frontApp
        defer { lastFront = front }
        guard board.changeCount != lastCount else { return }
        lastCount = board.changeCount
        guard ClipFilter.allows(types: board.types, fronts: [front, lastFront], excluded: excluded),
              let content = board.read() else { return }
        switch content {
        case .text(let text) where text.utf8.count > 5_000_000: return
        case .image(let data) where data.count > 50_000_000: return
        default: add(content, app: front)
        }
    }

    private func add(_ content: ClipContent, app: SourceApp?) {
        let (kept, dropped) = history.add(Clip(content, app: app, date: .now))
        if case .image(let data) = content { images.save(data, for: kept.id) }
        images.delete(dropped.map(\.id))
        // An undo would bring back a list without this clip.
        forgetRemoved()
        save()
    }

    // MARK: Actions

    /// Puts a clip back on the pasteboard and moves it to the front.
    func copy(_ clip: Clip) {
        let content: ClipContent?
        switch clip.kind {
        case .text: content = .text(clip.text)
        case .link: content = URL(string: clip.text).map(ClipContent.link)
        case .files:
            let files = clip.files.filter { FileManager.default.fileExists(atPath: $0.path) }
            content = files.isEmpty ? nil : .files(files)
        case .image: content = images.load(clip.id).map(ClipContent.image)
        }
        guard let content else {
            problem = clip.kind == .files ? "That file is gone" : "That image is gone"
            return
        }
        problem = nil
        board.write(content)
        lastCount = board.changeCount
        history.touch(clip.id, at: .now)
        save()
        copied = clip.id
        feedback?.cancel()
        feedback = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.5))
            if !Task.isCancelled { self?.copied = nil }
        }
    }

    func togglePin(_ clip: Clip) { history.togglePin(clip.id); save() }

    func remove(_ clip: Clip) {
        if beforeRemoval == nil { beforeRemoval = history }
        history.remove(clip.id)
        save()
    }

    func clear() {
        if beforeRemoval == nil { beforeRemoval = history }
        history.clear()
        save()
    }

    func undo() {
        guard let beforeRemoval else { return }
        history = beforeRemoval
        self.beforeRemoval = nil
        save()
    }

    /// - Parameter index: where it was, when a removal is undone.
    func exclude(_ app: SourceApp, at index: Int? = nil) {
        guard !excluded.contains(where: { $0.bundleID == app.bundleID }) else { return }
        excluded.insert(app, at: min(index ?? excluded.count, excluded.count))
        save()
    }

    func include(_ app: SourceApp) { excluded.removeAll { $0.bundleID == app.bundleID }; save() }

    // MARK: Disk

    /// Once undo is over, the images of removed clips go too.
    private func forgetRemoved() {
        guard let before = beforeRemoval else { return }
        beforeRemoval = nil
        images.delete(Set(before.clips.map(\.id)).subtracting(history.clips.map(\.id)))
    }

    /// Bundles quick changes into one write.
    private func save() {
        saving?.cancel()
        saving = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            if !Task.isCancelled { self?.saveNow() }
        }
    }

    func saveNow() {
        saving?.cancel()
        saving = nil
        do { try store.save(Saved(history: history, excluded: excluded)) } catch { problem = "Unable to save the history" }
    }

    func loadThumbnail(_ clip: Clip) async {
        guard clip.kind == .image, thumbnails[clip.id] == nil, loading.insert(clip.id).inserted else { return }
        let image = await images.thumbnail(clip.id, side: 340)
        loading.remove(clip.id)
        thumbnails[clip.id] = image
    }

    // MARK: Views

    public func expanded(_ placement: CardPlacement) -> some View { ClipboardPage(card: self) }
    public func strip(_ side: StripSide) -> some View { ClipboardStrip(card: self, side: side) }
    public func settings() -> some View { ClipboardSettings(card: self) }
}
