import AppKit
import NotchCore
import NotchDesign
import NotchServices
import SwiftUI

/// Made-up data in a temporary folder that is removed afterwards.
final class Demo {
    let folder = FileManager.default.temporaryDirectory.appending(path: "nd-\(UUID().uuidString.prefix(8))")
    let sharing = DemoSharing()
    let previewer = DemoPreview()
    let pasteboard = DemoPasteboard()
    let permission = DemoPermission("Clipboard", reason: "Choose Allow for NotchDeck under Paste from Other Apps.")
    let calendars = DemoCalendars()
    let calendarPermission = DemoPermission("Calendar", reason: "Allow Full Access for NotchDeck under Calendars.")
    let player = DemoPlayer()
    let volume = DemoVolume()
    let brightness = DemoBrightness()
    let agentHooks = DemoAgentHooks()
    let opener = DemoOpener()
    var storage: URL { folder.appending(path: "storage") }

    var services: CardServices {
        var services = CardServices()
        services.sharing = sharing
        services.previewer = previewer
        services.pasteboard = pasteboard
        services.pasteboardPermission = permission
        services.players = [player]
        services.calendars = calendars
        services.calendarPermission = calendarPermission
        services.volume = volume
        services.brightness = brightness
        // The real socket, in the demo's own folder. No agent's settings are read or changed.
        services.agentHooks = { [agentHooks] _ in agentHooks }
        services.sessionOpener = opener
        return services
    }

    func cleanUp() { try? FileManager.default.removeItem(at: folder); agentHooks.cleanUp() }

    static func picture(_ type: NSBitmapImageRep.FileType) -> Data {
        let view = NSHostingView(rootView: Wallpaper().frame(width: 640, height: 480))
        view.frame = NSRect(x: 0, y: 0, width: 640, height: 480)
        let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
        view.cacheDisplay(in: view.bounds, to: bitmap)
        return bitmap.representation(using: type, properties: [:])!
    }

    /// A picture, a document, a table, a folder and a note.
    func makeFiles() throws -> [URL] {
        let disk = FileManager.default, files = folder.appending(path: "files")
        try disk.createDirectory(at: files.appending(path: "Trip photos"), withIntermediateDirectories: true)
        let photo = Self.picture(.jpeg)
        try photo.write(to: files.appending(path: "Harbor.jpg"))
        for number in 1...3 { try photo.write(to: files.appending(path: "Trip photos/\(number).jpg")) }
        let page = NSTextView(frame: NSRect(x: 0, y: 0, width: 612, height: 792))
        page.string = "Lease 2027\n\n" + String(repeating: "This is a made-up document for testing. ", count: 60)
        page.font = .systemFont(ofSize: 18)
        try page.dataWithPDF(inside: page.bounds).write(to: files.appending(path: "Lease 2027.pdf"))
        try Data("Month,Rent,Food\nJan,900,310\nFeb,900,295\n".utf8).write(to: files.appending(path: "Budget.csv"))
        try Data("A made-up note that will go missing.".utf8).write(to: files.appending(path: "Old notes.txt"))
        return ["Harbor.jpg", "Lease 2027.pdf", "Budget.csv", "Trip photos", "Old notes.txt"].map { files.appending(path: $0) }
    }
}

final class DemoSharing: FileSharing {
    private(set) var sent = 0
    func airDrop(_ files: [URL]) -> Bool { sent += files.count; return true }
}

final class DemoPreview: FilePreviewing {
    private(set) var previewed: [URL] = []
    func preview(_ files: [URL]) { previewed = files }
    func reveal(_ files: [URL]) {}
    func open(_ files: [URL]) {}
}

/// Stands in for the general pasteboard. The owner's clipboard is never read or changed.
final class DemoPasteboard: PasteboardAccess {
    private(set) var changeCount = 0
    private(set) var types: [String] = []
    private(set) var content: ClipContent?
    var frontApp: SourceApp? = SourceApp(bundleID: "com.example.notes", name: "Notes")
    func read() -> ClipContent? { content }
    func write(_ content: ClipContent) { self.content = content; changeCount += 1 }
    func copy(_ content: ClipContent, marks: [String] = []) { write(content); types = marks }
}

/// Says no until it is asked, and counts how often that happens.
final class DemoPermission: Permission {
    let name: String
    let reason: String
    let settingsURL: URL? = nil
    private(set) var requests = 0
    var answer = PermissionStatus.granted
    private var current = PermissionStatus.notDetermined
    init(_ name: String, reason: String) { self.name = name; self.reason = reason }
    func status() async -> PermissionStatus { current }
    func request() async -> PermissionStatus { requests += 1; current = answer; return answer }
    func change(to status: PermissionStatus) { current = status }
}

/// A music app that exists only here. The owner's players are never asked anything.
final class DemoPlayer: MediaPlayer {
    let app = SourceApp(bundleID: "com.example.player", name: "Player")
    var isRunning = true
    var status = PermissionStatus.notDetermined
    var answer = PermissionStatus.granted
    private(set) var asked = 0
    private(set) var sent: [MediaCommand] = []
    var song: NowPlaying? = NowPlaying(trackID: "1", title: "Paper Boats", artist: "The Made-Up Band", duration: 214, position: 73,
                                       asOf: .now, isPlaying: true, volume: 60)
    private var continuation: AsyncStream<MediaChange>.Continuation?

    func access(asking: Bool) async -> PermissionStatus {
        guard isRunning else { return .unavailable }
        if asking, status == .notDetermined { asked += 1; status = answer }
        return status
    }
    func nowPlaying() async throws -> NowPlaying? { song }
    func artwork() async -> Data? { Demo.picture(.png) }
    func perform(_ command: MediaCommand) async throws {
        sent.append(command)
        if command == .playPause { song?.isPlaying.toggle() }
    }
    func changes() -> AsyncStream<MediaChange> {
        let (stream, continuation) = AsyncStream<MediaChange>.makeStream()
        self.continuation = continuation
        return stream
    }
    func announce(_ change: MediaChange) { continuation?.yield(change) }
}

/// Levels that belong to nothing, so the owner's volume and brightness stay put.
final class DemoVolume: VolumeControlling {
    private(set) var volume: Volume? = Volume(level: 0.5, isMuted: false, device: "Speakers")
    private var changed: (() -> Void)?
    func setLevel(_ level: Double) { volume?.level = level; changed?() }
    func setMuted(_ muted: Bool) { volume?.isMuted = muted; changed?() }
    func startWatching(_ changed: @escaping () -> Void) { self.changed = changed }
    func stopWatching() { changed = nil }
}

final class DemoBrightness: BrightnessControlling {
    private(set) var level: Double? = 0.7
    private var changed: (() -> Void)?
    func setLevel(_ level: Double) { self.level = level; changed?() }
    func startWatching(_ changed: @escaping () -> Void) { self.changed = changed }
    func stopWatching() { changed = nil }
}

/// Made-up plans, always a few minutes away. The owner's calendars are never opened.
final class DemoCalendars: CalendarAccess {
    private let home = CalendarInfo(id: "home", title: "Home", color: EventColor(red: 0.96, green: 0.70, blue: 0.24))
    private let work = CalendarInfo(id: "work", title: "Work", color: EventColor(red: 0.38, green: 0.66, blue: 1))
    private(set) lazy var all = [
        make("Design chat", in: 11.8, 30, work, link: "https://zoom.us/j/000000"), make("Lunch with Sam", in: 130, 60, home),
        make("Dentist", in: 280, 45, home), make("Team breakfast", in: 1440, 60, work, link: "https://meet.google.com/abc-defg-hij"),
    ]
    private var changed: (() -> Void)?

    private func make(_ title: String, in minutes: Double, _ length: Double, _ calendar: CalendarInfo, link: String? = nil) -> CalendarEvent {
        let start = Date.now.addingTimeInterval(minutes * 60)
        return CalendarEvent(id: title, title: title, start: start, end: start.addingTimeInterval(length * 60), calendar: calendar,
                             link: JoinLink.find(in: [link]))
    }
    func events(from start: Date, to end: Date) async -> [CalendarEvent] { all.filter { $0.start < end && $0.end > start } }
    func calendars() async -> [CalendarInfo] { [home, work] }
    func add(title: String, start: Date, end: Date) async throws -> String {
        all.append(CalendarEvent(id: title, title: title, start: start, end: end, calendar: home))
        return title
    }
    func undoAdd(_ token: String) async throws { all.removeAll { $0.id == token } }
    func clear() { all = []; changed?() }
    func startWatching(_ changed: @escaping () -> Void) { self.changed = changed }
    func stopWatching() { changed = nil }
}

/// Settings of agents that exist only here.
final class DemoAgentHooks: AgentConnecting {
    private let real: SystemAgentHooks
    private let home: URL
    init() {
        home = FileManager.default.temporaryDirectory.appending(path: "nd-home-\(UUID().uuidString.prefix(8))")
        real = SystemAgentHooks(home: home, helper: URL(filePath: "/Applications/NotchDeck.app/Contents/Helpers/notchdeck-hook"), backups: home.appending(path: "backups"))
        try? FileManager.default.createDirectory(at: home.appending(path: ".claude"), withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: home.appending(path: ".codex"), withIntermediateDirectories: true)
        try? Data("{\n  \"model\": \"opus\"\n}\n".utf8).write(to: settings)
    }
    var settings: URL { home.appending(path: ".claude/settings.json") }
    func cleanUp() { try? FileManager.default.removeItem(at: home) }
    func connection(to agent: AgentKind) async -> AgentConnection { await real.connection(to: agent) }
    func change(for agent: AgentKind, connecting: Bool, limits: Bool?) async throws -> HookChange { try await real.change(for: agent, connecting: connecting, limits: limits) }
    func apply(_ change: HookChange) async throws { try await real.apply(change) }
}

final class DemoOpener: SessionOpening {
    private(set) var opened: [SessionPlace] = []
    func open(_ place: SessionPlace) async -> Bool { opened.append(place); return true }
}

/// Runs the hook inside this app the way an agent would, against the demo's socket.
struct DemoAgent {
    let socket: URL
    var session = "one", folder = "/Users/sam/Code/shop"

    /// Runs until the hook ends. Returns what it printed.
    @discardableResult
    func send(_ event: String, _ more: [String: Any] = [:], agent: String = "claude", waits: Bool = false) -> DemoHook {
        let body: [String: Any] = ["session_id": session, "cwd": folder, "hook_event_name": event]
        return DemoHook(try! JSONSerialization.data(withJSONObject: body.merging(more) { $1 }), arguments: [agent] + (waits ? ["ask"] : []), socket: socket)
    }
    /// As Claude Code's status line.
    @discardableResult
    func status(_ body: [String: Any], pass: Bool = false) -> DemoHook {
        DemoHook(try! JSONSerialization.data(withJSONObject: body), arguments: ["claude", "limits"] + (pass ? ["pass"] : []), socket: socket)
    }
    func ask(_ tool: String, _ input: [String: Any], suggestions: [[String: Any]] = []) -> DemoHook {
        send("PermissionRequest", ["tool_name": tool, "tool_input": input, "permission_suggestions": suggestions], waits: true)
    }
}

final class DemoHook {
    private let task = Process(), out = Pipe()
    init(_ input: Data, arguments: [String], socket: URL) {
        let pipe = Pipe()
        task.executableURL = Bundle.main.bundleURL.appending(path: "Contents/Helpers/notchdeck-hook")
        task.arguments = arguments
        task.environment = ["NOTCHDECK_SOCKET": socket.path, "TERM_PROGRAM": "Demo", "SECRET_TOKEN": "never sent"]
        task.standardInput = pipe
        task.standardOutput = out
        try? task.run()
        // Large inputs would fill the pipe and wait for the reader.
        DispatchQueue.global().async { @Sendable in try? pipe.fileHandleForWriting.write(contentsOf: input); try? pipe.fileHandleForWriting.close() }
    }
    var isRunning: Bool { task.isRunning }
    var status: Int32 { task.terminationStatus }
    /// Only after it ended.
    lazy var output = String(decoding: (try? out.fileHandleForReading.readToEnd()) ?? Data(), as: UTF8.self)
    func kill() { task.terminate() }
}
