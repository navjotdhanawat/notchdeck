import Foundation

public nonisolated protocol FileArchiving: Sendable {
    /// Makes one new zip in `folder`. The files stay as they are, and nothing is replaced.
    func zip(_ files: [URL], into folder: URL) async throws -> URL
}

/// Uses macOS's own `ditto`, which keeps folders, links and metadata intact.
public nonisolated struct SystemArchiver: FileArchiving {
    public init() {}

    @concurrent public func zip(_ files: [URL], into folder: URL) async throws -> URL {
        let disk = FileManager.default
        let work = disk.temporaryDirectory.appending(path: "notchdeck-zip-\(UUID().uuidString)")
        let contents = work.appending(path: "contents"), result = work.appending(path: "result.zip")
        try disk.createDirectory(at: contents, withIntermediateDirectories: true)
        defer { try? disk.removeItem(at: work) }

        // Copies cost no space on the same disk. Two files of one name both fit in.
        for file in files {
            try Task.checkCancellation()
            try disk.copyItem(at: file, to: FreeName.url(for: file.lastPathComponent, in: contents))
        }
        try await run("/usr/bin/ditto", ["-c", "-k", "--sequesterRsrc", contents.path, result.path])

        try disk.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = files.count == 1 ? files[0].deletingPathExtension().lastPathComponent : "Archive"
        // `moveItem` fails when the name was taken meanwhile, so it can never replace a file.
        for _ in 0..<5 {
            let target = FreeName.url(for: name + ".zip", in: folder)
            do {
                try disk.moveItem(at: result, to: target)
                return target
            } catch CocoaError.fileWriteFileExists { continue }
        }
        throw CocoaError(.fileWriteFileExists)
    }

    private func run(_ tool: String, _ arguments: [String]) async throws {
        let process = Process()
        process.executableURL = URL(filePath: tool)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        let (ended, continuation) = AsyncStream<Void>.makeStream()
        process.terminationHandler = { @Sendable _ in continuation.finish() }
        try process.run()
        await withTaskCancellationHandler {
            for await _ in ended {}
        } onCancel: { process.terminate() }
        // The stream also ends early when this task is cancelled.
        process.waitUntilExit()
        try Task.checkCancellation()
        guard process.terminationStatus == 0 else { throw CocoaError(.fileWriteUnknown) }
    }
}

public nonisolated enum FreeName {
    /// `Name.ext`, then `Name 2.ext`, and so on.
    public static func url(for name: String, in folder: URL) -> URL {
        let plain = URL(filePath: name)
        let base = plain.deletingPathExtension().lastPathComponent, ending = plain.pathExtension
        var number = 1
        var url = folder.appending(path: name)
        while (try? url.checkResourceIsReachable()) == true || (try? FileManager.default.destinationOfSymbolicLink(atPath: url.path)) != nil {
            number += 1
            url = folder.appending(path: "\(base) \(number)" + (ending.isEmpty ? "" : ".\(ending)"))
        }
        return url
    }
}
