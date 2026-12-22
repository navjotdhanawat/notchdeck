import AppKit
import NotchCore
import NotchServices
import Testing
@testable import MediaCard

final class FakePlayer: MediaPlayer {
    let app: SourceApp
    var isRunning = true
    var status = PermissionStatus.granted
    var answer = PermissionStatus.granted
    var asked = 0
    var song: NowPlaying?
    var error: (any Error)?
    var sent: [MediaCommand] = []
    var listeners = 0
    private var continuation: AsyncStream<MediaChange>.Continuation?

    init(_ name: String, song: NowPlaying? = nil) { app = SourceApp(bundleID: name, name: name); self.song = song }
    func access(asking: Bool) async -> PermissionStatus {
        guard isRunning else { return .unavailable }
        if asking, status == .notDetermined { asked += 1; status = answer }
        return status
    }
    func nowPlaying() async throws -> NowPlaying? { if let error { throw error }; return song }
    func artwork() async -> Data? { nil }
    func perform(_ command: MediaCommand) async throws {
        sent.append(command)
        if command == .playPause { song?.isPlaying.toggle() }
    }
    func changes() -> AsyncStream<MediaChange> {
        listeners += 1
        let (stream, continuation) = AsyncStream<MediaChange>.makeStream()
        continuation.onTermination = { _ in Task { @MainActor in self.listeners -= 1 } }
        self.continuation = continuation
        return stream
    }
    func announce(_ change: MediaChange) { continuation?.yield(change) }
}

func song(_ title: String, playing: Bool = true, position: Double = 10) -> NowPlaying {
    NowPlaying(trackID: title, title: title, artist: "Artist", duration: 200, position: position, asOf: .now, isPlaying: playing, volume: 50)
}
func until(_ condition: () -> Bool) async { for _ in 0..<300 where !condition() { try? await Task.sleep(for: .milliseconds(5)) } }

struct MediaCardTests {
    @Test func positionRunsOnlyWhilePlaying() {
        let start = Date(timeIntervalSince1970: 0)
        var song = NowPlaying(trackID: "", title: "", artist: "", duration: 100, position: 90, asOf: start, isPlaying: true, volume: 0)
        #expect(song.position(at: start + 5) == 95)
        #expect(song.position(at: start + 60) == 100)
        #expect(song.position(at: start - 5) == 90)
        song.isPlaying = false
        #expect(song.position(at: start + 60) == 90)
        song.duration = 0; song.isPlaying = true
        #expect(song.position(at: start + 60) == 150)
    }

    @Test(arguments: [(0.0, "0:00"), (61.9, "1:01"), (3725, "1:02:05"), (-3, "0:00")])
    func clocks(seconds: Double, text: String) { #expect(Clock.text(seconds) == text) }

    @Test func picksThePlayerThatPlays() async throws {
        let music = FakePlayer("Music", song: song("Paused", playing: false)), spotify = FakePlayer("Spotify", song: song("Loud"))
        let card = MediaCard(players: [music, spotify])
        try await card.start()
        #expect(card.song?.title == "Loud")
        #expect(card.live?.label == "playing Loud by Artist")
        card.send(.next)
        await until { !spotify.sent.isEmpty }
        #expect(spotify.sent == [.next] && music.sent.isEmpty)
        card.stop()
        await until { spotify.listeners == 0 }
        #expect(music.listeners == 0 && spotify.listeners == 0)
        #expect(card.live == nil)
    }

    @Test func aStoppingPlayerDoesNotTakeOver() async throws {
        let music = FakePlayer("Music", song: song("Loud")), spotify = FakePlayer("Spotify")
        let card = MediaCard(players: [music, spotify])
        try await card.start()
        spotify.song = song("Other", playing: false)
        spotify.announce(.changed)
        try await Task.sleep(for: .milliseconds(40))
        #expect(card.song?.title == "Loud")
        spotify.song = song("Other")
        spotify.announce(.changed)
        await until { card.song?.title == "Other" }
        #expect(card.song?.title == "Other")
        spotify.isRunning = false
        spotify.announce(.quit)
        await until { card.song?.title == "Loud" }
        #expect(card.song?.title == "Loud")
        card.stop()
    }

    @Test func pausingShowsAtOnceAndEndsLiveInfo() async throws {
        let music = FakePlayer("Music", song: song("A"))
        let card = MediaCard(players: [music])
        try await card.start()
        card.send(.playPause)
        #expect(card.song?.isPlaying == false)
        #expect(card.live == nil)
        await until { music.sent == [.playPause] }
        #expect(music.sent == [.playPause])
        card.stop()
    }

    @Test func aPlayerOpenedLaterIsNotAskedAboutByItself() async throws {
        let music = FakePlayer("Music", song: song("A"))
        music.isRunning = false
        music.status = .notDetermined
        let card = MediaCard(players: [music])
        #expect(await card.requiredPermissions[0].request() == .unavailable)
        try await card.start()
        #expect(card.content == .nothing)
        music.isRunning = true
        music.announce(.changed)
        await until { card.content != .nothing }
        #expect(card.content == .needsAccess(music.app, isDenied: false))
        #expect(music.asked == 0)
        card.askForAccess()
        await until { card.song != nil }
        #expect(music.asked == 1 && card.song?.title == "A")
        card.stop()
    }

    @Test func oneAllowedPlayerIsEnough() async {
        let music = FakePlayer("Music"), spotify = FakePlayer("Spotify")
        music.status = .denied
        #expect(await MediaPermission(players: [music, spotify]).status() == .granted)
        spotify.isRunning = false
        #expect(await MediaPermission(players: [music, spotify]).status() == .denied)
        music.status = .notDetermined; music.answer = .denied
        #expect(await MediaPermission(players: [music]).request() == .denied)
    }

    @Test func anUnresponsivePlayerIsExplained() async throws {
        let music = FakePlayer("Music")
        music.error = CocoaError(.featureUnsupported)
        let card = MediaCard(players: [music])
        try await card.start()
        guard case .failed = card.content else { Issue.record("\(card.content)"); return }
        music.error = nil
        music.song = song("Back")
        card.refresh()
        await until { card.song != nil }
        #expect(card.song?.title == "Back")
        card.stop()
    }
}
