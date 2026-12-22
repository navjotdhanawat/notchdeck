import NotchCore
import NotchDesign
import NotchServices
import SwiftUI

/// Holds references to files. It never deletes, moves or changes one.
@Observable
public final class FilesCard: FileDropReceiving {
    public let id: CardID = "files"
    public let title = "Files"
    public let summary = "Keeps files within reach, and sends or zips them."
    public let icon = "tray.fill"
    public let accent = Accent.amber.color
    public let widgetWidth: WidgetWidth? = .fixed(52)
    public var badge: Int { files.count }
    /// A second row peeks in at the bottom, so it is clear that the list goes on.
    public var pageSize: CGSize { CGSize(width: 640, height: files.isEmpty ? 136 : files.count > 5 ? 232 : 208) }

    private(set) var files: [KeptFile] = []
    private(set) var facts: [KeptFile.ID: FileFacts] = [:]
    private(set) var thumbnails: [KeptFile.ID: CGImage] = [:]
    var selection: Set<KeptFile.ID> = []
    /// A short word about the last action, beside the camera.
    private(set) var note: Note?
    private(set) var isZipping = false
    /// What Remove took out, until the deck closes.
    private(set) var removed: [KeptFile]?

    struct Note: Equatable {
        let text: String
        var isProblem = false
    }

    let archives: URL
    private let store: VersionedStore<[KeptFile]>
    private let archiver: any FileArchiving
    private let sharing: any FileSharing
    let previewer: any FilePreviewing
    private let thumbnailer: any ThumbnailProviding
    @ObservationIgnored private var refresh: Task<Void, Never>?
    @ObservationIgnored private var zipping: Task<Void, Never>?

    public init(storage: URL, archiver: any FileArchiving, sharing: any FileSharing,
                previewer: any FilePreviewing, thumbnails: any ThumbnailProviding) {
        store = VersionedStore(name: "files", in: storage, version: 1)
        archives = storage.appending(path: "Archives")
        self.archiver = archiver
        self.sharing = sharing
        self.previewer = previewer
        thumbnailer = thumbnails
    }

    // MARK: Lifecycle

    public func start() async throws {
        let store = store
        let loaded = try await Task.detached { try store.load() }.value
        files = loaded.value ?? []
        if case .setAside = loaded { note = Note(text: "The old list was unreadable", isProblem: true) }
        refreshFacts()
    }

    public func stop() {
        refresh?.cancel()
        zipping?.cancel()
        isZipping = false
        files = []; facts = [:]; thumbnails = [:]; selection = []; removed = nil; note = nil
    }

    public func pageAppeared(byShortcut: Bool) { refreshFacts() }

    public func deckClosed() {
        removed = nil
        selection = []
        if !isZipping { note = nil }
    }

    // MARK: Dropping

    public let dropZones = [
        DropZone(id: "keep", title: "Keep", detail: "Hold them here for later", icon: "tray.and.arrow.down", isMain: true),
        DropZone(id: "airdrop", title: "AirDrop", detail: "Send nearby", icon: "dot.radiowaves.left.and.right"),
        DropZone(id: "zip", title: "Zip", detail: "New archive", icon: "archivebox"),
    ]

    public func drop(_ urls: [URL], on zone: DropZone.ID) {
        switch zone {
        case "airdrop": airDrop(urls)
        case "zip": zip(urls)
        default: keep(urls)
        }
    }

    /// New ones go first. A file that is already here moves to the front.
    func keep(_ urls: [URL]) {
        var fresh: [KeptFile] = []
        for url in urls {
            if let index = files.firstIndex(where: { facts[$0.id]?.url?.standardizedFileURL == url.standardizedFileURL }) {
                fresh.append(files.remove(at: index))
            } else if let file = try? KeptFile(url) {
                fresh.append(file)
            }
        }
        guard !fresh.isEmpty else {
            note = Note(text: "Unable to keep that", isProblem: true)
            return
        }
        files.insert(contentsOf: fresh, at: 0)
        note = Note(text: "Kept \(Self.count(fresh.count))")
        removed = nil
        save()
        refreshFacts()
    }

    // MARK: Actions

    /// The selected files, or all of them. Missing ones are left out.
    var targets: [KeptFile] {
        files.filter { (selection.isEmpty || selection.contains($0.id)) && facts[$0.id]?.isMissing != true }
    }
    var targetURLs: [URL] { targets.compactMap { facts[$0.id]?.url } }

    func airDrop(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        note = sharing.airDrop(urls) ? nil : Note(text: "AirDrop is not available", isProblem: true)
    }

    func zip(_ urls: [URL]) {
        guard !urls.isEmpty, !isZipping else { return }
        isZipping = true
        note = Note(text: "Zipping \(Self.count(urls.count))…")
        zipping = Task { [archiver, archives, weak self] in
            do {
                let zip = try await archiver.zip(urls, into: archives)
                guard !Task.isCancelled else { return }
                self?.isZipping = false
                self?.keep([zip])
                self?.note = Note(text: "Made \(zip.lastPathComponent)")
            } catch {
                guard !Task.isCancelled else { return }
                self?.isZipping = false
                self?.note = Note(text: "Unable to zip: \(error.localizedDescription)", isProblem: true)
            }
        }
    }

    /// Drops the references. The files on disk stay where they are.
    func remove(_ ids: Set<KeptFile.ID>) {
        guard !ids.isEmpty else { return }
        removed = files
        files.removeAll { ids.contains($0.id) }
        selection.subtract(ids)
        note = nil
        save()
    }

    func removeTargets() { remove(selection.isEmpty ? Set(files.map(\.id)) : selection) }

    func undoRemove() {
        guard let removed else { return }
        files = removed
        self.removed = nil
        save()
        refreshFacts()
    }

    func select(_ id: KeptFile.ID, adding: Bool) {
        if adding { selection.formSymmetricDifference([id]) } else { selection = [id] }
    }

    func toggleSelectAll() { selection = selection.count == files.count ? [] : Set(files.map(\.id)) }

    /// What a drag that starts on this file carries: the whole selection when it is part of it.
    func dragged(from id: KeptFile.ID) -> [URL] {
        let ids = selection.contains(id) ? files.map(\.id).filter(selection.contains) : [id]
        return ids.compactMap { facts[$0]?.url }
    }

    // MARK: Disk

    private func save() {
        do { try store.save(files) } catch { note = Note(text: "Unable to save the list", isProblem: true) }
    }

    /// Looks again at every file, away from the main thread.
    private func refreshFacts() {
        refresh?.cancel()
        let files = files
        refresh = Task { [weak self, thumbnailer] in
            let read = await Task.detached { files.map { FileFacts.read($0) } }.value
            guard !Task.isCancelled, let self else { return }
            facts = Dictionary(uniqueKeysWithValues: read.map { ($0.updated.id, $0.facts) })
            let updated = read.map(\.updated)
            if updated != self.files, updated.map(\.id) == self.files.map(\.id) {
                self.files = updated
                save()
            }
            thumbnails = thumbnails.filter { facts[$0.key]?.isMissing == false }
            for (facts, file) in read where thumbnails[file.id] == nil {
                guard let url = facts.url else { continue }
                let image = await thumbnailer.thumbnail(of: url, size: CGSize(width: 104, height: 76), scale: 2)
                guard !Task.isCancelled else { return }
                thumbnails[file.id] = image
            }
        }
    }

    static func count(_ number: Int) -> String { number == 1 ? "1 file" : "\(number) files" }

    // MARK: Views

    @ViewBuilder public func expanded(_ placement: CardPlacement) -> some View {
        switch placement {
        case .page: FilesPage(card: self)
        case .widget: FilesWidget(card: self)
        }
    }
    public func strip(_ side: StripSide) -> some View { FilesStrip(card: self, side: side) }
    public func settings() -> some View { FilesSettings(card: self) }
}
