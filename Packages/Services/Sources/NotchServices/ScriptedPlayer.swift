import AppKit
import NotchCore

/// Controls Music or Spotify with Apple events, the way AppleScript does.
public final class ScriptedPlayer: MediaPlayer {
    public nonisolated struct Kind: Sendable {
        let app: SourceApp
        /// Posted to every app when the song or state changes. Not documented by Apple or Spotify.
        let notification: String
        let commandClass: String
        let idCode: String
        /// Spotify counts a song's length in milliseconds.
        let durationScale: Double
        /// Spotify gives a web address for the artwork, Music the picture itself.
        let artworkIsAddress: Bool

        public static let music = Kind(
            app: SourceApp(bundleID: "com.apple.Music", name: "Music"), notification: "com.apple.Music.playerInfo",
            commandClass: "hook", idCode: "pPIS", durationScale: 1, artworkIsAddress: false)
        public static let spotify = Kind(
            app: SourceApp(bundleID: "com.spotify.client", name: "Spotify"), notification: "com.spotify.client.PlaybackStateChanged",
            commandClass: "spfy", idCode: "ID  ", durationScale: 0.001, artworkIsAddress: true)
    }

    private let kind: Kind
    public var app: SourceApp { kind.app }
    public init(_ kind: Kind) { self.kind = kind }

    private var process: NSRunningApplication? {
        NSRunningApplication.runningApplications(withBundleIdentifier: kind.app.bundleID).first { !$0.isTerminated }
    }
    public var isRunning: Bool { process != nil }

    public func access(asking: Bool) async -> PermissionStatus {
        guard let pid = process?.processIdentifier else { return .unavailable }
        return await AppleEvents.run { AppleEvents.access(to: pid, asking: asking) }
    }

    public func nowPlaying() async throws -> NowPlaying? {
        guard let pid = process?.processIdentifier else { return nil }
        let kind = kind
        return try await AppleEvents.run {
            let events = AppleEvents(pid: pid)
            let state = try events.get(events.property("pPlS")).enumCodeValue
            guard state != AppleEvents.code("kPSS") else { return nil }
            let track = events.property("pTrk")
            func text(_ code: String) throws -> String { try events.get(events.property(code, of: track)).stringValue ?? "" }
            let title = try text("pnam")
            guard !title.isEmpty else { return nil }
            // The position last, so it is as fresh as its date.
            let duration = (try? events.get(events.property("pDur", of: track)).doubleValue) ?? 0
            let volume = (try? events.get(events.property("pVol")).int32Value) ?? 100
            let artist = (try? text("pArt")) ?? "", id = (try? text(kind.idCode)) ?? ""
            let position = (try? events.get(events.property("pPos")).doubleValue) ?? 0
            return NowPlaying(trackID: id.isEmpty ? title + artist : id, title: title, artist: artist, duration: duration * kind.durationScale,
                              position: position, asOf: .now, isPlaying: state == AppleEvents.code("kPSP"), volume: Int(volume))
        }
    }

    public func artwork() async -> Data? {
        guard let pid = process?.processIdentifier else { return nil }
        let kind = kind
        let found = try? await AppleEvents.run { () -> Data? in
            let events = AppleEvents(pid: pid)
            let track = events.property("pTrk")
            if kind.artworkIsAddress { return try events.get(events.property("aUrl", of: track)).stringValue.map { Data($0.utf8) } }
            return try events.get(events.property("pRaw", of: events.first("cArt", of: track))).data
        }
        guard let data = found ?? nil else { return nil }
        return kind.artworkIsAddress ? await Self.download(String(decoding: data, as: UTF8.self)) : data
    }

    public func perform(_ command: MediaCommand) async throws {
        guard let pid = process?.processIdentifier else { throw AppleEvents.Failure(code: procNotFound) }
        let suite = kind.commandClass
        try await AppleEvents.run {
            let events = AppleEvents(pid: pid)
            switch command {
            case .playPause: try events.send(suite, "PlPs")
            case .next: try events.send(suite, "Next")
            case .previous: try events.send(suite, "Prev")
            case .seek(let seconds): try events.set(events.property("pPos"), to: NSAppleEventDescriptor(double: seconds))
            case .volume(let level): try events.set(events.property("pVol"), to: NSAppleEventDescriptor(int32: Int32(level)))
            }
        }
    }

    public func changes() -> AsyncStream<MediaChange> {
        let (stream, continuation) = AsyncStream<MediaChange>.makeStream(bufferingPolicy: .bufferingNewest(4))
        let bundleID = kind.app.bundleID
        let observers = Observers()
        observers.add(DistributedNotificationCenter.default(), Notification.Name(kind.notification)) { _ in continuation.yield(.changed) }
        observers.add(NSWorkspace.shared.notificationCenter, NSWorkspace.didTerminateApplicationNotification) { note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            if app?.bundleIdentifier == bundleID { continuation.yield(.quit) }
        }
        continuation.onTermination = { _ in Task { @MainActor in observers.removeAll() } }
        return stream
    }

    /// Only Spotify's own picture servers.
    nonisolated static func isAllowedArtwork(_ url: URL) -> Bool {
        guard url.scheme == "https", let host = url.host()?.lowercased() else { return false }
        return ["scdn.co", "spotifycdn.com"].contains { host == $0 || host.hasSuffix("." + $0) }
    }

    @concurrent private nonisolated static func download(_ address: String) async -> Data? {
        guard let url = URL(string: address), isAllowedArtwork(url),
              let (data, response) = try? await URLSession(configuration: .ephemeral).data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return data
    }
}

/// Keeps notification observers together, so none is left behind.
final class Observers {
    private var tokens: [(NotificationCenter, any NSObjectProtocol)] = []
    func add(_ center: NotificationCenter, _ name: Notification.Name, _ handle: @escaping @Sendable (Notification) -> Void) {
        tokens.append((center, center.addObserver(forName: name, object: nil, queue: .main, using: handle)))
    }
    func removeAll() {
        for (center, token) in tokens { center.removeObserver(token) }
        tokens = []
    }
}

/// The few Apple events the players need. Every call blocks, so use `run`.
nonisolated struct AppleEvents {
    struct Failure: LocalizedError {
        let code: Int
        var errorDescription: String? {
            switch code {
            case Int(errAEEventNotPermitted), Int(errAEEventWouldRequireUserConsent): "Access is not allowed."
            case Int(errAETimeout): "The app didn’t answer in time."
            default: "The app reported error \(code)."
            }
        }
    }

    private static let queue = DispatchQueue(label: "media.appleevents", qos: .userInitiated)

    static func run<Value: Sendable>(_ work: @escaping @Sendable () throws -> Value) async throws -> Value {
        try await withCheckedThrowingContinuation { continuation in queue.async { continuation.resume(with: Result(catching: work)) } }
    }
    static func run<Value: Sendable>(_ work: @escaping @Sendable () -> Value) async -> Value {
        await withCheckedContinuation { continuation in queue.async { continuation.resume(returning: work()) } }
    }

    static func access(to pid: pid_t, asking: Bool) -> PermissionStatus {
        let target = NSAppleEventDescriptor(processIdentifier: pid)
        guard let address = target.aeDesc else { return .unavailable }
        switch AEDeterminePermissionToAutomateTarget(address, typeWildCard, typeWildCard, asking) {
        case noErr: return .granted
        case OSStatus(errAEEventNotPermitted): return .denied
        case OSStatus(errAEEventWouldRequireUserConsent): return .notDetermined
        default: return .unavailable
        }
    }

    static func code(_ text: String) -> FourCharCode { text.utf8.reduce(0) { $0 << 8 | FourCharCode($1) } }

    let target: NSAppleEventDescriptor
    init(pid: pid_t) { target = NSAppleEventDescriptor(processIdentifier: pid) }

    // MARK: Naming things

    func property(_ code: String, of owner: NSAppleEventDescriptor = .null()) -> NSAppleEventDescriptor {
        specifier(want: Self.code("prop"), form: Self.code("prop"), data: NSAppleEventDescriptor(typeCode: Self.code(code)), owner: owner)
    }

    func first(_ type: String, of owner: NSAppleEventDescriptor) -> NSAppleEventDescriptor {
        specifier(want: Self.code(type), form: Self.code("indx"), data: NSAppleEventDescriptor(int32: 1), owner: owner)
    }

    private func specifier(want: FourCharCode, form: FourCharCode, data: NSAppleEventDescriptor, owner: NSAppleEventDescriptor) -> NSAppleEventDescriptor {
        let record = NSAppleEventDescriptor.record()
        record.setDescriptor(NSAppleEventDescriptor(typeCode: want), forKeyword: Self.code("want"))
        record.setDescriptor(NSAppleEventDescriptor(enumCode: form), forKeyword: Self.code("form"))
        record.setDescriptor(data, forKeyword: Self.code("seld"))
        record.setDescriptor(owner, forKeyword: Self.code("from"))
        return record.coerce(toDescriptorType: Self.code("obj ")) ?? record
    }

    // MARK: Sending

    func get(_ thing: NSAppleEventDescriptor) throws -> NSAppleEventDescriptor {
        guard let value = try send("core", "getd", about: thing).paramDescriptor(forKeyword: Self.code("----")) else {
            throw Failure(code: Int(errAENoSuchObject))
        }
        return value
    }

    func set(_ thing: NSAppleEventDescriptor, to value: NSAppleEventDescriptor) throws {
        try send("core", "setd", about: thing, data: value)
    }

    @discardableResult
    func send(_ suite: String, _ command: String, about thing: NSAppleEventDescriptor? = nil, data: NSAppleEventDescriptor? = nil) throws -> NSAppleEventDescriptor {
        let event = NSAppleEventDescriptor(eventClass: Self.code(suite), eventID: Self.code(command), targetDescriptor: target,
                                           returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
        if let thing { event.setParam(thing, forKeyword: Self.code("----")) }
        if let data { event.setParam(data, forKeyword: Self.code("data")) }
        // Never lets a stray event raise the permission prompt.
        let quietly = NSAppleEventDescriptor.SendOptions(rawValue: UInt(kAEDoNotPromptForUserConsent))
        do {
            let reply = try event.sendEvent(options: [.waitForReply, .neverInteract, quietly], timeout: 4)
            let code = reply.paramDescriptor(forKeyword: Self.code("errn"))?.int32Value ?? 0
            guard code == 0 else { throw Failure(code: Int(code)) }
            return reply
        } catch let error as NSError where !(error is Failure) {
            throw Failure(code: error.code)
        }
    }
}
