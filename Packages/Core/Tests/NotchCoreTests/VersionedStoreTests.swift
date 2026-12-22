import Foundation
import Testing
@testable import NotchCore

nonisolated struct Note: Codable, Equatable, Sendable { var text: String; var stars: Int }

final class VersionedStoreTests {
    let folder = FileManager.default.temporaryDirectory.appending(path: "notchdeck-store-\(UUID().uuidString)")
    deinit { try? FileManager.default.removeItem(at: folder) }

    func store(version: Int = 1, migrations: [Int: VersionedStore<Note>.Migration] = [:]) -> VersionedStore<Note> {
        VersionedStore(name: "note", in: folder, version: version, migrations: migrations)
    }
    func write(_ text: String) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(text.utf8).write(to: store().url)
    }

    @Test func roundTripsPrivately() throws {
        #expect(try store().load().value == nil)
        try store().save(Note(text: "hi", stars: 2))
        #expect(try store().load().value == Note(text: "hi", stars: 2))
        let mode = try FileManager.default.attributesOfItem(atPath: store().url.path)[.posixPermissions] as? Int
        #expect(mode == 0o600)
    }

    @Test func migratesStepByStep() throws {
        try write(#"{"version":1,"payload":{"body":"old"}}"#)
        let migrated = try store(version: 3, migrations: [
            1: { ["text": ($0 as? [String: Any])?["body"] ?? ""] },
            2: { var note = $0 as? [String: Any] ?? [:]; note["stars"] = 0; return note },
        ]).load().value
        #expect(migrated == Note(text: "old", stars: 0))
    }

    @Test(arguments: ["not json", #"{"version":9,"payload":{"text":"future","stars":1}}"#, #"{"version":1,"payload":{"text":5}}"#, ""])
    func setsUnreadableFilesAside(content: String) throws {
        try write(content)
        guard case .setAside(let kept) = try store().load() else { Issue.record("not set aside"); return }
        #expect(try String(contentsOf: kept, encoding: .utf8) == content)
        // A second bad file does not replace the first.
        try write("again")
        guard case .setAside(let second) = try store().load() else { Issue.record("not set aside"); return }
        #expect(second != kept)
        #expect(try String(contentsOf: kept, encoding: .utf8) == content)
    }
}
