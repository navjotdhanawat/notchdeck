import AppKit
import NotchCore

public nonisolated enum ClipContent: Equatable, Sendable {
    case text(String)
    case link(URL)
    /// PNG or TIFF data.
    case image(Data)
    case files([URL])
}

public nonisolated struct SourceApp: Equatable, Sendable, Codable {
    public let bundleID: String
    public let name: String
    public init(bundleID: String, name: String) {
        self.bundleID = bundleID
        self.name = name
    }
}

/// The general pasteboard. Looking at `changeCount` and `types` does not read what was copied.
@MainActor public protocol PasteboardAccess {
    var changeCount: Int { get }
    var types: [String] { get }
    var frontApp: SourceApp? { get }
    /// Reads the contents. Call it only after `types` was checked for secrets.
    func read() -> ClipContent?
    func write(_ content: ClipContent)
}

public final class SystemPasteboard: PasteboardAccess {
    private let board: NSPasteboard
    public init(_ board: NSPasteboard = .general) { self.board = board }

    public var changeCount: Int { board.changeCount }
    public var types: [String] { (board.types ?? []).map(\.rawValue) }
    public var frontApp: SourceApp? {
        NSWorkspace.shared.frontmostApplication.flatMap { app in
            app.bundleIdentifier.map { SourceApp(bundleID: $0, name: app.localizedName ?? $0) }
        }
    }

    public func read() -> ClipContent? {
        if let files = board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !files.isEmpty {
            return .files(files)
        }
        if let text = board.string(forType: .string), !text.isEmpty {
            return Self.link(in: text).map(ClipContent.link) ?? .text(text)
        }
        return (board.data(forType: .png) ?? board.data(forType: .tiff)).map(ClipContent.image)
    }

    public func write(_ content: ClipContent) {
        board.clearContents()
        switch content {
        case .text(let text): board.setString(text, forType: .string)
        case .link(let url):
            board.writeObjects([url as NSURL])
            board.setString(url.absoluteString, forType: .string)
        case .image(let data): board.setData(data, forType: data.starts(with: [0x89, 0x50, 0x4E, 0x47]) ? .png : .tiff)
        case .files(let urls): board.writeObjects(urls as [NSURL])
        }
    }

    /// A web address and nothing else.
    nonisolated static func link(in text: String) -> URL? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count < 4096, !text.contains(where: \.isWhitespace), let url = URL(string: text),
              let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme), url.host()?.isEmpty == false else { return nil }
        return url
    }
}

/// macOS can ask, allow or refuse when an app reads the pasteboard. "Ask" would ask on every
/// single copy, so a history needs Allow.
public final class PasteboardPermission: Permission {
    public let name = "Clipboard"
    public let reason = "Choose Allow for NotchDeck under Paste from Other Apps."
    public let settingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Pasteboard")
    private let board: NSPasteboard
    private let defaults: UserDefaults
    private static let worksKey = "pasteboardWorksWithoutAsking"

    public init(board: NSPasteboard = .general, defaults: UserDefaults = .standard) {
        self.board = board
        self.defaults = defaults
    }

    public func status() async -> PermissionStatus {
        switch board.accessBehavior {
        case .alwaysAllow: .granted
        case .ask, .alwaysDeny: .denied
        case .default: defaults.bool(forKey: Self.worksKey) ? .granted : .notDetermined
        @unknown default: .notDetermined
        }
    }

    public func request() async -> PermissionStatus {
        // There is no call to ask. The first read makes macOS ask, and then it reports a choice.
        _ = board.string(forType: .string)
        if board.accessBehavior == .default { defaults.set(true, forKey: Self.worksKey) }
        return await status()
    }
}
