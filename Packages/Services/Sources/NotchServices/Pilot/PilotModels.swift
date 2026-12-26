// Pilot is a mock for now, so release builds leave it out.
#if DEBUG
import Foundation
import NotchCore

/// The models an addon needs on this Mac.
@MainActor public protocol ModelInstalling {
    /// In bytes.
    var size: Int64 { get }
    var isInstalled: Bool { get }
    func install(_ report: @escaping @MainActor (InstallProgress) -> Void) async throws
    func uninstall() throws
}

/// Takes as long as a short download and writes a few bytes per model. Uses no network. The files are real, so
/// cancelling, trying again and removing are too.
public final class SimulatedModels: ModelInstalling {
    /// Made-up names and sizes. The real models are not chosen yet.
    private static let models: [(name: String, size: Int64)] = [("speech", 600_000_000), ("vision", 3_200_000_000), ("voice", 200_000_000)]

    /// Exists only when everything is there: it gets this name last.
    private let folder: URL
    private var unfinished: URL { folder.appendingPathExtension("partial") }
    private let seconds: Double

    public init(folder: URL, seconds: Double = 8) {
        self.folder = folder
        self.seconds = seconds
    }

    public var size: Int64 { Self.models.map(\.size).reduce(0, +) }
    public var isInstalled: Bool { FileManager.default.fileExists(atPath: folder.path) }

    public func install(_ report: @escaping @MainActor (InstallProgress) -> Void) async throws {
        let files = FileManager.default
        try remove(unfinished)
        do {
            try files.createDirectory(at: unfinished, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            var done: Int64 = 0
            for model in Self.models {
                let parts: Int64 = 20
                for part in 1...parts {
                    try await Task.sleep(for: .seconds(seconds * 0.85 * Double(model.size) / Double(size) / Double(parts)))
                    let have = model.size * part / parts
                    report(InstallProgress(step: "Downloading \(model.name), \(have.formatted(.byteCount(style: .file))) of \(model.size.formatted(.byteCount(style: .file)))",
                                           fraction: 0.9 * Double(done + have) / Double(size)))
                }
                try Data("A stand-in for the \(model.name) model.\n".utf8).write(to: unfinished.appending(path: model.name + ".model"))
                done += model.size
            }
            report(InstallProgress(step: "Getting ready", fraction: 0.95))
            try await Task.sleep(for: .seconds(seconds * 0.15))
            try remove(folder)
            try files.moveItem(at: unfinished, to: folder)
        } catch {
            try? remove(unfinished)
            throw error
        }
    }

    public func uninstall() throws {
        try remove(unfinished)
        try remove(folder)
    }

    private func remove(_ url: URL) throws {
        if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
    }
}
#endif
