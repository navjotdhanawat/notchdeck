import Foundation

/// Finds a file again after it was moved or renamed, without holding a copy of it.
public nonisolated enum FileReferences {
    public static func bookmark(for url: URL) throws -> Data { try url.bookmarkData() }

    /// `nil` when the file is gone or its disk is not connected. Never shows a dialog.
    public static func resolve(_ bookmark: Data) -> (url: URL, isStale: Bool)? {
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: bookmark, options: [.withoutUI, .withoutMounting],
                                 relativeTo: nil, bookmarkDataIsStale: &stale),
              FileManager.default.fileExists(atPath: url.path) else { return nil }
        return (url, stale)
    }
}
