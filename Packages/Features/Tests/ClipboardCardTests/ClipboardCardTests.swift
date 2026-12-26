import AppKit
import NotchCore
import NotchServices
import Testing
@testable import ClipboardCard

final class FakeBoard: PasteboardAccess {
    var changeCount = 0
    var types: [String] = []
    var frontApp: SourceApp? = SourceApp(bundleID: "com.example.notes", name: "Notes")
    var content: ClipContent?
    var reads = 0
    func read() -> ClipContent? { reads += 1; return content }
    func write(_ content: ClipContent) { self.content = content; changeCount += 1 }
    func copy(_ content: ClipContent, types: [String] = ["public.utf8-plain-text"]) {
        self.content = content; self.types = types; changeCount += 1
    }
}

struct ClipHistoryTests {
    func clip(_ text: String, app: String = "Notes") -> Clip {
        Clip(.text(text), app: SourceApp(bundleID: app, name: app), date: Date(timeIntervalSince1970: 0))
    }

    @Test func copyingAgainMovesToTheFrontAndKeepsThePin() {
        var history = ClipHistory()
        let first = clip("a")
        history.add(first); history.add(clip("b"))
        history.togglePin(first.id)
        history.add(clip("a"))
        #expect(history.clips.map(\.text) == ["a", "b"])
        #expect(history.clips[0].isPinned && history.clips[0].id == first.id)
    }

    @Test func theLimitDropsTheOldestButNeverPinned() {
        var history = ClipHistory()
        let pinned = clip("pinned")
        history.add(pinned); history.togglePin(pinned.id)
        var dropped: [Clip] = []
        for number in 0..<205 { dropped += history.add(clip("\(number)")).dropped }
        #expect(history.clips.count == 200)
        #expect(history.clips.contains { $0.id == pinned.id })
        #expect(dropped.map(\.text) == ["0", "1", "2", "3", "4", "5"])
        history.clear()
        #expect(history.clips.map(\.text) == ["pinned"])
    }

    @Test func morePinsThanTheLimitAllStay() {
        var history = ClipHistory()
        for number in 0..<203 { let clip = clip("\(number)"); history.add(clip); history.togglePin(clip.id) }
        #expect(history.clips.count == 203)
    }

    @Test(arguments: [("cafe", 1), ("CAFÉ", 1), ("safari", 1), ("nothing", 0), ("  ", 3), ("link", 1)])
    func searchIgnoresCaseAndAccents(query: String, count: Int) {
        var history = ClipHistory()
        history.add(clip("Café at nine")); history.add(clip("Gate code", app: "Safari"))
        history.add(Clip(.link(URL(string: "https://example.com")!), app: nil, date: .now))
        #expect(history.matching(query, kind: nil).count == count)
        #expect(history.matching("", kind: .link).count == 1)
    }

    @Test(arguments: ClipFilter.secretTypes.sorted())
    func secretsAreRefused(type: String) {
        #expect(!ClipFilter.allows(types: ["public.utf8-plain-text", type], fronts: [], excluded: []))
    }

    @Test func excludedAppsAreRefusedNowOrAMomentAgo() {
        let vault = SourceApp(bundleID: "com.1password.1password", name: "1Password"), other = SourceApp(bundleID: "x", name: "X")
        #expect(!ClipFilter.allows(types: [], fronts: [vault, nil], excluded: ClipFilter.defaultExcluded))
        #expect(!ClipFilter.allows(types: [], fronts: [other, vault], excluded: ClipFilter.defaultExcluded))
        #expect(ClipFilter.allows(types: [], fronts: [other, nil], excluded: ClipFilter.defaultExcluded))
    }

    @Test(arguments: [(0.0, "now"), (59, "now"), (60, "1 min"), (3599, "59 min"), (7200, "2 h"), (200_000, "2 d"), (-5, "now")])
    func agesAreShort(seconds: Double, text: String) {
        #expect(Age.text(since: Date(timeIntervalSince1970: 0), now: Date(timeIntervalSince1970: seconds)) == text)
    }
}

final class ClipboardCardTests {
    let folder = FileManager.default.temporaryDirectory.appending(path: "notchdeck-clips-\(UUID().uuidString)")
    let board = FakeBoard()
    deinit { try? FileManager.default.removeItem(at: folder) }

    func makeCard() async throws -> ClipboardCard {
        // The long interval keeps the timer out of the way: tests look by hand.
        let card = ClipboardCard(storage: folder, pasteboard: board, permission: nil, interval: 3600)
        try await card.start()
        return card
    }
    func imageFiles() -> Int { ((try? FileManager.default.contentsOfDirectory(atPath: folder.appending(path: "Clipboard Images").path)) ?? []).count }

    @Test func recordsFourKinds() async throws {
        let card = try await makeCard()
        for content: ClipContent in [.text("a"), .link(URL(string: "https://example.com/x")!), .image(Data([1, 2])), .files([URL(filePath: "/tmp/dummy a.txt")])] {
            board.copy(content); card.look()
        }
        #expect(card.history.clips.map(\.kind) == [.files, .image, .link, .text])
        #expect(card.history.clips[0].app?.name == "Notes")
        #expect(card.history.clips[0].files == [URL(filePath: "/tmp/dummy a.txt")])
        card.stop()
    }

    @Test func secretsAreNeverEvenRead() async throws {
        let card = try await makeCard()
        board.copy(.text("hunter2"), types: ["public.utf8-plain-text", "org.nspasteboard.ConcealedType"])
        card.look()
        board.frontApp = SourceApp(bundleID: "com.bitwarden.desktop", name: "Bitwarden")
        board.copy(.text("hunter2"))
        card.look()
        card.saveNow()
        #expect(board.reads == 0)
        #expect(card.history.clips.isEmpty)
        #expect(!(try String(contentsOf: folder.appending(path: "clipboard.json"), encoding: .utf8)).contains("hunter2"))
        card.stop()
    }

    @Test func whatWasThereBeforeTurningOnIsIgnored() async throws {
        board.copy(.text("before"))
        let card = try await makeCard()
        card.look()
        #expect(board.reads == 0)
        card.stop()
    }

    @Test func copyingAClipDoesNotRecordItAgain() async throws {
        let card = try await makeCard()
        board.copy(.text("a")); card.look()
        board.copy(.text("b")); card.look()
        card.copy(card.history.clips[1])
        card.look()
        #expect(board.content == .text("a"))
        #expect(card.history.clips.map(\.text) == ["a", "b"])
        card.stop()
    }

    @Test func clearCanBeUndoneUntilTheDeckCloses() async throws {
        let card = try await makeCard()
        board.copy(.image(Data([1, 2, 3]))); card.look()
        board.copy(.text("keep")); card.look()
        card.togglePin(card.history.clips[0])
        card.clear()
        #expect(card.history.clips.map(\.text) == ["keep"])
        card.undo()
        #expect(card.history.clips.count == 2)
        card.copy(card.history.clips[1])
        #expect(board.content == .image(Data([1, 2, 3])))
        card.clear()
        card.deckClosed()
        card.undo()
        #expect(card.history.clips.count == 1)
        for _ in 0..<100 where imageFiles() > 0 { try await Task.sleep(for: .milliseconds(5)) }
        #expect(imageFiles() == 0)
        card.stop()
    }

    @Test func anAppThatWasRemovedGoesBackToItsPlace() async throws {
        let card = try await makeCard(), before = card.excluded
        card.include(before[1])
        #expect(!card.excluded.contains(before[1]))
        card.exclude(before[1], at: 1)
        #expect(card.excluded == before)
        card.stop()
    }

    @Test func survivesARestartPrivately() async throws {
        let card = try await makeCard()
        board.copy(.text("a")); card.look()
        card.exclude(SourceApp(bundleID: "com.example.bank", name: "Bank"))
        card.stop()
        #expect(card.history.clips.isEmpty)
        let next = try await makeCard()
        #expect(next.history.clips.map(\.text) == ["a"])
        #expect(next.excluded.contains { $0.name == "Bank" })
        let mode = try FileManager.default.attributesOfItem(atPath: folder.appending(path: "clipboard.json").path)[.posixPermissions] as? Int
        #expect(mode == 0o600)
        next.stop()
    }
}
