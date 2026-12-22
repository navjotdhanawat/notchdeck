import Foundation

/// Which folder or workspace an editor made from VS Code has open around a session.
///
/// Opening that again brings its window forward. The session's own folder would not do: an agent that
/// works in a folder below it would get a new window.
nonisolated enum EditorWindows {
    /// Bundle identifier to the editor's folder in Application Support.
    static let editors = ["com.microsoft.VSCode": "Code", "com.microsoft.VSCodeInsiders": "Code - Insiders", "com.todesktop.230313mzl4w4u92": "Cursor"]

    @concurrent static func project(of place: SessionPlace, support: URL = .applicationSupportDirectory) async -> URL? {
        guard let editor = place.bundleID.flatMap({ editors[$0] }), !place.folder.isEmpty,
              let data = try? Data(contentsOf: support.appending(path: "\(editor)/User/globalStorage/storage.json")) else { return nil }
        let (folders, workspaces) = open(data)
        let inWorkspaces = workspaces.flatMap { file in
            ((try? Data(contentsOf: file)).map { members($0, of: file) } ?? []).map { (folder: $0, opens: file) }
        }
        return closest(to: place.folder, among: folders.map { ($0, $0) } + inWorkspaces)
    }

    /// The editor writes this down as soon as a window opens. Folders on other machines are left out.
    static func open(_ storage: Data) -> (folders: [URL], workspaces: [URL]) {
        let root = (try? JSONSerialization.jsonObject(with: storage)) as? [String: Any]
        let open = root?["backupWorkspaces"] as? [String: Any]
        func files(_ list: String, _ key: String) -> [URL] {
            (open?[list] as? [[String: Any]] ?? []).compactMap { ($0[key] as? String).flatMap(URL.init(string:)) }.filter(\.isFileURL)
        }
        return (files("folders", "folderUri"), files("workspaces", "configURIPath"))
    }

    /// The folders in a `.code-workspace` file. One with comments in it is not read.
    static func members(_ workspace: Data, of file: URL) -> [URL] {
        let root = (try? JSONSerialization.jsonObject(with: workspace)) as? [String: Any]
        return (root?["folders"] as? [[String: Any]] ?? []).compactMap { folder in
            (folder["path"] as? String).map { URL(filePath: $0, relativeTo: file.deletingLastPathComponent()).standardizedFileURL }
        }
    }

    static func closest(to folder: String, among all: [(folder: URL, opens: URL)]) -> URL? {
        // An agent reports the real folder, an editor the way it was opened, which may be a link. Foundation
        // leaves out "/private" only for what exists, so it goes in any case.
        func parts(_ url: URL) -> [String] {
            let all = url.resolvingSymlinksInPath().pathComponents
            return all.starts(with: ["/", "private"]) ? ["/"] + all.dropFirst(2) : all
        }
        let session = parts(URL(filePath: folder))
        return all.filter { session.starts(with: parts($0.folder)) }.max { parts($0.folder).count < parts($1.folder).count }?.opens
    }
}
