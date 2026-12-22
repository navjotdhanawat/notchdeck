import AppKit
import NotchCore
import NotchServices
import Testing
@testable import FilesCard

nonisolated struct NoThumbnails: ThumbnailProviding {
    func thumbnail(of file: URL, size: CGSize, scale: CGFloat) async -> CGImage? { nil }
}
nonisolated struct BrokenArchiver: FileArchiving {
    func zip(_ files: [URL], into folder: URL) async throws -> URL { throw CocoaError(.fileWriteOutOfSpace) }
}
final class FakeSharing: FileSharing {
    var sent: [[URL]] = []
    var works = true
    func airDrop(_ files: [URL]) -> Bool { sent.append(files); return works }
}
final class FakePreview: FilePreviewing {
    var previewed: [URL] = []
    func preview(_ files: [URL]) { previewed = files }
    func reveal(_ files: [URL]) {}
    func open(_ files: [URL]) {}
}

/// Dummy files in a temporary folder. No real file is ever used.
final class FilesCardTests {
    let folder = FileManager.default.temporaryDirectory.appending(path: "notchdeck-files-\(UUID().uuidString)")
    let sharing = FakeSharing(), preview = FakePreview()
    init() throws { try FileManager.default.createDirectory(at: folder.appending(path: "in"), withIntermediateDirectories: true) }
    deinit { try? FileManager.default.removeItem(at: folder) }

    func file(_ name: String) throws -> URL {
        let url = folder.appending(path: "in/" + name)
        try Data("content of \(name)".utf8).write(to: url)
        return url
    }
    func makeCard(archiver: any FileArchiving = SystemArchiver()) async throws -> FilesCard {
        let card = FilesCard(storage: folder.appending(path: "store"), archiver: archiver, sharing: sharing,
                             previewer: preview, thumbnails: NoThumbnails())
        try await card.start()
        return card
    }
    func until(_ condition: () -> Bool) async {
        for _ in 0..<600 where !condition() { try? await Task.sleep(for: .milliseconds(5)) }
    }
    func contents() throws -> [String: Data] {
        let root = folder.appending(path: "in")
        return try FileManager.default.contentsOfDirectory(atPath: root.path)
            .reduce(into: [:]) { $0[$1] = try Data(contentsOf: root.appending(path: $1)) }
    }

    @Test func everyActionLeavesTheOriginalsUntouched() async throws {
        let urls = [try file("a.txt"), try file("b.txt"), try file("c.txt")]
        let before = try contents()
        let card = try await makeCard()
        card.drop(urls, on: "keep")
        await until { card.facts.count == 3 }
        card.drop([urls[0]], on: "airdrop")
        card.drop(urls, on: "zip")
        await until { !card.isZipping }
        card.remove([card.files.last!.id])
        card.undoRemove()
        card.selection = []
        card.removeTargets()
        #expect(card.files.isEmpty)
        card.stop()
        #expect(try contents() == before)
        #expect(sharing.sent == [[urls[0]]])
    }

    @Test func keepsReferencesAcrossRestarts() async throws {
        let url = try file("a.txt")
        let card = try await makeCard()
        card.keep([url])
        card.stop()
        try FileManager.default.moveItem(at: url, to: folder.appending(path: "in/renamed.txt"))
        let next = try await makeCard()
        await until { next.facts.count == 1 }
        #expect(next.files.map(\.name) == ["renamed.txt"])
        #expect(next.badge == 1)
    }

    @Test func aMissingFileSaysSoAndIsNotSent() async throws {
        let gone = try file("gone.txt"), here = try file("here.txt")
        let card = try await makeCard()
        card.keep([gone, here])
        try FileManager.default.removeItem(at: gone)
        card.pageAppeared(byShortcut: false)
        await until { card.facts.values.contains { $0.isMissing } }
        #expect(card.targets.map(\.name) == ["here.txt"])
        #expect(card.facts[card.files[0].id]?.detail == "Missing")
        #expect(card.dragged(from: card.files[0].id).isEmpty)
    }

    @Test func keepingAFileTwiceMovesItToTheFront() async throws {
        let a = try file("a.txt"), b = try file("b.txt")
        let card = try await makeCard()
        card.keep([a, b])
        await until { card.facts.count == 2 }
        card.keep([b])
        #expect(card.files.map(\.name) == ["b.txt", "a.txt"])
    }

    @Test func zipIsKeptAndAFailureIsExplained() async throws {
        let url = try file("a.txt")
        let card = try await makeCard()
        card.zip([url])
        await until { !card.isZipping }
        #expect(card.files.map(\.name) == ["a.zip"])
        #expect(card.note?.text == "Made a.zip")
        let broken = try await makeCard(archiver: BrokenArchiver())
        broken.zip([url])
        await until { !broken.isZipping }
        #expect(broken.note?.isProblem == true)
    }

    @Test func dragsCarryTheSelectionAndOnlyCopy() async throws {
        let card = try await makeCard()
        card.keep([try file("a.txt"), try file("b.txt"), try file("c.txt")])
        await until { card.facts.count == 3 }
        let ids = card.files.map(\.id)
        card.select(ids[0], adding: false)
        card.select(ids[2], adding: true)
        #expect(card.dragged(from: ids[2]).map(\.lastPathComponent) == ["a.txt", "c.txt"])
        #expect(card.dragged(from: ids[1]).map(\.lastPathComponent) == ["b.txt"])
        #expect(FileHandleView.offered == .copy)
    }

    @Test func anUnreadableListIsSetAside() async throws {
        let store = folder.appending(path: "store")
        try FileManager.default.createDirectory(at: store, withIntermediateDirectories: true)
        try Data("broken".utf8).write(to: store.appending(path: "files.json"))
        let card = try await makeCard()
        #expect(card.files.isEmpty)
        #expect(card.note?.isProblem == true)
        #expect(try String(contentsOf: store.appending(path: "files.unreadable-1.json"), encoding: .utf8) == "broken")
    }
}
