import Foundation
import NotchCore

public nonisolated struct NowPlaying: Equatable, Sendable {
    public var trackID: String
    public var title: String
    public var artist: String
    /// Zero for a live stream.
    public var duration: Double
    public var position: Double
    /// When `position` was true.
    public var asOf: Date
    public var isPlaying: Bool
    /// 0 to 100.
    public var volume: Int

    public init(trackID: String, title: String, artist: String, duration: Double, position: Double, asOf: Date, isPlaying: Bool, volume: Int) {
        self.trackID = trackID
        self.title = title
        self.artist = artist
        self.duration = duration
        self.position = position
        self.asOf = asOf
        self.isPlaying = isPlaying
        self.volume = volume
    }

    /// Worked out from the last known position, so nothing has to be asked every second.
    public func position(at date: Date) -> Double {
        let now = isPlaying ? position + max(0, date.timeIntervalSince(asOf)) : position
        return duration > 0 ? min(max(now, 0), duration) : max(now, 0)
    }
}

public nonisolated enum MediaCommand: Equatable, Sendable { case playPause, next, previous, seek(Double), volume(Int) }
public nonisolated enum MediaChange: Equatable, Sendable { case changed, quit }

/// One music app. Everything but `changes` runs away from the main thread.
@MainActor public protocol MediaPlayer: AnyObject, Sendable {
    var app: SourceApp { get }
    var isRunning: Bool { get }
    /// `unavailable` while the app is not open. Shows a prompt only when `asking`.
    func access(asking: Bool) async -> PermissionStatus
    /// `nil` when nothing is loaded.
    func nowPlaying() async throws -> NowPlaying?
    func artwork() async -> Data?
    func perform(_ command: MediaCommand) async throws
    /// Tells when the song or state changed, or the app quit, for as long as it is listened to.
    func changes() -> AsyncStream<MediaChange>
}

/// macOS asks once per music app. The card can run with any one of them.
public final class MediaPermission: Permission {
    public let name = "Music player"
    public let reason = "Allow NotchDeck to see and change songs, under Automation."
    public let settingsURL = MediaPermission.settings
    public static let settings = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")
    private let players: [any MediaPlayer]

    public init(players: [any MediaPlayer]) { self.players = players }
    public func status() async -> PermissionStatus { await check(asking: false) }
    public func request() async -> PermissionStatus { await check(asking: true) }

    private func check(asking: Bool) async -> PermissionStatus {
        var found: [PermissionStatus] = []
        for player in players where player.isRunning { found.append(await player.access(asking: asking)) }
        if found.contains(.granted) { return .granted }
        if found.contains(.notDetermined) { return .notDetermined }
        // With no player open there is nobody to ask about yet.
        return found.contains(.denied) ? .denied : .unavailable
    }
}
