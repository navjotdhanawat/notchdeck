import Foundation
import Testing
@testable import NotchServices

/// Works only in its own temporary folder, on files it made itself.
final class Sandbox {
    let folder = FileManager.default.temporaryDirectory.appending(path: "notchdeck-test-\(UUID().uuidString)")
    init() { try! FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
    deinit { try? FileManager.default.removeItem(at: folder) }
    func file(_ path: String, _ text: String = "dummy") throws -> URL {
        let url = folder.appending(path: path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
        return url
    }
    /// Every path under the folder with its bytes.
    func snapshot(of name: String) throws -> [String: Data] {
        var found: [String: Data] = [:]
        let root = folder.appending(path: name)
        for path in try FileManager.default.subpathsOfDirectory(atPath: root.path) {
            found[path] = try? Data(contentsOf: root.appending(path: path))
        }
        return found
    }
}

struct ArchiverTests {
    func names(in zip: URL) throws -> [String] {
        let process = Process(), pipe = Pipe()
        process.executableURL = URL(filePath: "/usr/bin/zipinfo")
        process.arguments = ["-1", zip.path]
        process.standardOutput = pipe
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        return String(decoding: data, as: UTF8.self).split(separator: "\n").map(String.init).filter { !$0.hasPrefix("__MACOSX") }.sorted()
    }

    @Test func zipsFilesAndFoldersAndLeavesThemAlone() async throws {
        let box = Sandbox()
        let files = [try box.file("in/a.txt", "one"), try box.file("in/other/a.txt", "two"), try box.file("in/folder/deep.txt").deletingLastPathComponent()]
        let before = try box.snapshot(of: "in")
        let zip = try await SystemArchiver().zip(files, into: box.folder.appending(path: "out"))
        #expect(zip.lastPathComponent == "Archive.zip")
        #expect(try names(in: zip) == ["a 2.txt", "a.txt", "folder/", "folder/deep.txt"])
        #expect(try box.snapshot(of: "in") == before)
    }

    @Test func neverReplacesAnArchive() async throws {
        let box = Sandbox()
        let file = try box.file("in/report.txt"), taken = try box.file("out/report.zip", "mine")
        let first = try await SystemArchiver().zip([file], into: box.folder.appending(path: "out"))
        let second = try await SystemArchiver().zip([file], into: box.folder.appending(path: "out"))
        #expect(first.lastPathComponent == "report 2.zip")
        #expect(second.lastPathComponent == "report 3.zip")
        #expect(try String(contentsOf: taken, encoding: .utf8) == "mine")
    }

    @Test func aMissingFileFailsAndLeavesNothing() async throws {
        let box = Sandbox()
        let out = box.folder.appending(path: "out")
        await #expect(throws: (any Error).self) {
            try await SystemArchiver().zip([box.folder.appending(path: "gone.txt")], into: out)
        }
        #expect(!FileManager.default.fileExists(atPath: out.path))
    }
}

struct FileReferenceTests {
    @Test func followsARenameAndNoticesALoss() throws {
        let box = Sandbox()
        let file = try box.file("a.txt")
        let bookmark = try FileReferences.bookmark(for: file)
        let moved = box.folder.appending(path: "b.txt")
        try FileManager.default.moveItem(at: file, to: moved)
        #expect(FileReferences.resolve(bookmark)?.url.lastPathComponent == "b.txt")
        try FileManager.default.removeItem(at: moved)
        #expect(FileReferences.resolve(bookmark) == nil)
    }
}
