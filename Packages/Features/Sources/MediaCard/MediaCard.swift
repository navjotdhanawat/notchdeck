import NotchCore
import NotchDesign
import NotchServices
import SwiftUI

/// Shows and controls what plays in Music or Spotify.
@Observable
public final class MediaCard: NotchCard {
    enum Content: Equatable {
        case nothing
        /// The player is open, but macOS has not allowed the card to talk to it.
        case needsAccess(SourceApp, isDenied: Bool)
        case song(NowPlaying)
        case failed(String)
    }

    public let id: CardID = "media"
    public let title = "Media"
    public let summary = "Shows and controls what plays in Music and Spotify."
    public let icon = "music.note"
    public let accent = Accent.coral.color
    public let widgetWidth: WidgetWidth? = .flexible
    public let requiredPermissions: [any Permission]
    public var pageSize: CGSize { CGSize(width: 420, height: song == nil ? 136 : 200) }
    public var live: LiveInfo? {
        guard let song, song.isPlaying else { return nil }
        return LiveInfo(urgency: 10, label: song.artist.isEmpty ? "playing \(song.title)" : "playing \(song.title) by \(song.artist)")
    }

    private(set) var content = Content.nothing
    private(set) var artwork: CGImage?
    var showsVolume = false

    var song: NowPlaying? { if case .song(let song) = content { song } else { nil } }

    private let players: [any MediaPlayer]
    /// The player that changed last. The controls go there.
    @ObservationIgnored private(set) var active: (any MediaPlayer)?
    @ObservationIgnored private var listeners: [Task<Void, Never>] = []
    @ObservationIgnored private var refreshing: Task<Void, Never>?
    @ObservationIgnored private var artworkTrack: String?
    @ObservationIgnored private var artworkTask: Task<Void, Never>?

    public init(players: [any MediaPlayer]) {
        self.players = players
        requiredPermissions = [MediaPermission(players: players)]
    }

    // MARK: Lifecycle

    public func start() async throws {
        for player in players {
            let changes = player.changes()
            listeners.append(Task { [weak self] in
                for await change in changes { self?.heard(change, from: player) }
            })
        }
        await findPlayer()
    }

    public func stop() {
        listeners.forEach { $0.cancel() }
        listeners = []
        refreshing?.cancel()
        artworkTask?.cancel()
        active = nil
        content = .nothing
        artwork = nil
        artworkTrack = nil
        showsVolume = false
    }

    /// The position may have been changed in the player itself, which it does not announce.
    public func pageAppeared(byShortcut: Bool) { refresh() }
    public func deckClosed() { showsVolume = false }

    // MARK: Following

    private func heard(_ change: MediaChange, from player: any MediaPlayer) {
        switch change {
        case .changed:
            // A second player that stops does not take over from the one that plays.
            if let active, active !== player, song?.isPlaying == true {
                Task { if case .song(let other) = await read(player), other.isPlaying { self.active = player; show(.song(other)) } }
            } else {
                active = player
                refresh()
            }
        case .quit:
            guard active === player else { return }
            active = nil
            show(.nothing)
            Task { await findPlayer() }
        }
    }

    /// The open player that plays, or else one that has a song.
    private func findPlayer() async {
        var best: (any MediaPlayer, Content)?
        for player in players where player.isRunning {
            let content = await read(player)
            if case .song(let song) = content, song.isPlaying { best = (player, content); break }
            if best == nil || best!.1 == .nothing { best = (player, content) }
        }
        guard !Task.isCancelled, !listeners.isEmpty else { return }
        active = best?.0
        show(best?.1 ?? .nothing)
    }

    func refresh() {
        guard let player = active else {
            Task { await findPlayer() }
            return
        }
        refreshing?.cancel()
        refreshing = Task { [weak self] in
            guard let content = await self?.read(player), !Task.isCancelled else { return }
            self?.show(content)
        }
    }

    private func read(_ player: any MediaPlayer) async -> Content {
        switch await player.access(asking: false) {
        case .unavailable: return .nothing
        case .denied: return .needsAccess(player.app, isDenied: true)
        case .notDetermined: return .needsAccess(player.app, isDenied: false)
        case .granted:
            do { return try await player.nowPlaying().map(Content.song) ?? .nothing } catch { return .failed(error.localizedDescription) }
        }
    }

    private func show(_ next: Content) {
        if content != next { content = next }
        guard let song, let player = active else {
            artworkTask?.cancel()
            artwork = nil
            artworkTrack = nil
            return
        }
        guard artworkTrack != song.trackID else { return }
        artworkTrack = song.trackID
        artworkTask?.cancel()
        artworkTask = Task { [weak self] in
            var image: CGImage?
            // A streamed song often has its picture a moment later.
            for wait in [0, 800, 2000] {
                try? await Task.sleep(for: .milliseconds(wait))
                guard !Task.isCancelled else { return }
                image = await ArtworkImage.decode(await player.artwork())
                if image != nil { break }
            }
            if !Task.isCancelled { self?.artwork = image }
        }
    }

    // MARK: Controlling

    func send(_ command: MediaCommand) {
        guard let player = active, var song else { return }
        // Shown at once. The player's answer corrects it.
        song.position = song.position(at: .now)
        song.asOf = .now
        switch command {
        case .playPause: song.isPlaying.toggle()
        case .seek(let position): song.position = position
        case .volume(let level): song.volume = level
        case .next, .previous: break
        }
        content = .song(song)
        Task { [weak self] in
            do {
                try await player.perform(command)
                if case .volume = command { return }
                try? await Task.sleep(for: .milliseconds(250))
                self?.refresh()
            } catch { self?.content = .failed(error.localizedDescription) }
        }
    }

    /// Allow Access, for a player that was opened after the card was turned on.
    func askForAccess() {
        guard let player = active else { return }
        Task { _ = await player.access(asking: true); refresh() }
    }

    func openPlayer() {
        let bundleID = active?.app.bundleID ?? "com.apple.Music"
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    // MARK: Views

    public func expanded(_ placement: CardPlacement) -> some View { MediaView(card: self, large: placement == .page) }
    @ViewBuilder public func compact(_ slot: CompactSlot) -> some View {
        switch slot {
        case .leading: ArtworkView(image: artwork).frame(width: 20, height: 20).clipShape(.rect(cornerRadius: 6, style: .continuous))
        case .trailing: Waveform(color: Accent.coral, playing: song?.isPlaying == true)
        case .below: EmptyView()
        }
    }
}

nonisolated enum ArtworkImage {
    /// Small on purpose: covers can be 3000 pixels wide.
    @concurrent static func decode(_ data: Data?) async -> CGImage? {
        guard let data, let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 160,
        ] as CFDictionary)
    }
}
