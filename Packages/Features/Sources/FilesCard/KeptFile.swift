import Foundation
import NotchServices

/// A reference to a file. The file itself is never touched.
nonisolated struct KeptFile: Codable, Identifiable, Equatable, Sendable {
    let id: UUID
    var bookmark: Data
    /// The last known name, for when the file has gone missing.
    var name: String

    init(_ url: URL) throws {
        id = UUID()
        bookmark = try FileReferences.bookmark(for: url)
        name = url.lastPathComponent
    }
}

/// What the disk says about a kept file right now.
nonisolated struct FileFacts: Equatable, Sendable {
    var url: URL?
    var detail = ""
    var isMissing: Bool { url == nil }

    static func read(_ file: KeptFile) -> (facts: FileFacts, updated: KeptFile) {
        guard let (url, isStale) = FileReferences.resolve(file.bookmark) else { return (FileFacts(url: nil, detail: "Missing"), file) }
        var updated = file
        updated.name = url.lastPathComponent
        if isStale, let fresh = try? FileReferences.bookmark(for: url) { updated.bookmark = fresh }
        return (FileFacts(url: url, detail: detail(of: url)), updated)
    }

    private static func detail(of url: URL) -> String {
        let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey, .fileSizeKey])
        if values?.isDirectory == true {
            guard values?.isPackage != true else { return "" }
            guard let count = try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil, options: .skipsHiddenFiles).count
            else { return "Folder" }
            return count == 1 ? "1 item" : "\(count) items"
        }
        return Int64(values?.fileSize ?? 0).formatted(.byteCount(style: .file))
    }
}
