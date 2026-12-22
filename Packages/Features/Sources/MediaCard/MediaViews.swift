import NotchCore
import NotchDesign
import NotchServices
import SwiftUI

struct MediaView: View {
    let card: MediaCard
    let large: Bool

    var body: some View {
        switch card.content {
        case .song(let song): PlayerView(card: card, song: song, large: large)
        case .nothing:
            message(CardMessage(icon: "music.note", title: "Nothing playing", detail: "Play something in Music or Spotify.",
                                action: "Open Music"), perform: card.openPlayer)
        case .needsAccess(let app, let isDenied):
            message(CardMessage(icon: "lock", title: "Can’t control \(app.name)", detail: "Allow it to see and change songs.",
                                action: isDenied ? "Open Settings" : "Allow Access")) {
                if isDenied, let url = MediaPermission.settings { NSWorkspace.shared.open(url) } else { card.askForAccess() }
            }
        case .failed(let reason):
            message(CardMessage(icon: "exclamationmark.triangle", title: "The player isn’t responding", detail: reason,
                                action: "Try Again"), perform: card.refresh)
        }
    }

    @ViewBuilder private func message(_ message: CardMessage, perform: @escaping () -> Void) -> some View {
        if large {
            CardStateView(message, accent: card.accent, perform: perform)
        } else {
            VStack(spacing: Space.sm) {
                Image(systemName: message.icon).font(.system(size: 20)).foregroundStyle(card.accent).accessibilityHidden(true)
                Text(message.title).font(.deckTitle).foregroundStyle(Palette.ink.color)
                if let action = message.action { Button(action, action: perform).buttonStyle(PillButtonStyle(prominent: false)) }
            }
            .frame(maxWidth: .infinity)
        }
    }
}

struct ArtworkView: View {
    let image: CGImage?
    var body: some View {
        if let image {
            Image(decorative: image, scale: 2).resizable().aspectRatio(contentMode: .fill)
        } else {
            Palette.wellStrong.overlay {
                GeometryReader { space in
                    Image(systemName: "music.note").font(.system(size: space.size.width * 0.45)).foregroundStyle(Palette.inkSoft.color)
                        .frame(width: space.size.width, height: space.size.height)
                }
            }
        }
    }
}

struct PlayerView: View {
    let card: MediaCard
    let song: NowPlaying
    let large: Bool

    var body: some View {
        VStack(spacing: large ? Space.md : Space.sm) {
            HStack(spacing: Space.md) {
                ArtworkView(image: card.artwork)
                    .frame(width: large ? 56 : 44, height: large ? 56 : 44)
                    .clipShape(.rect(cornerRadius: large ? 14 : 12, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(song.title).font(.deckHeadline).foregroundStyle(Palette.ink.color).help(song.title)
                    Text(song.artist).font(.deckBody).foregroundStyle(Palette.inkSoft.color)
                }
                .lineLimit(1)
                .accessibilityElement(children: .combine)
                Spacer(minLength: 0)
                Waveform(color: Accent.coral, playing: song.isPlaying)
            }
            if card.showsVolume { volume } else { progress }
            controls
        }
        .padding(.horizontal, large ? Space.sm : 0)
    }

    /// Redrawn once a second, and only while it can be seen.
    private var progress: some View {
        TimelineView(.animation(minimumInterval: 1, paused: !song.isPlaying)) { context in
            let position = song.position(at: context.date)
            HStack(spacing: Space.sm) {
                Text(Clock.text(position))
                SliderBar(value: song.duration > 0 ? position / song.duration : 0, label: "Position",
                          spoken: "\(Clock.text(position)) of \(Clock.text(song.duration))", step: song.duration > 0 ? 10 / song.duration : 0) {
                    if song.duration > 0 { card.send(.seek($0 * song.duration)) }
                }
                Text(song.duration > 0 ? "−" + Clock.text(song.duration - position) : "live")
            }
            .font(.deckMono)
            .foregroundStyle(Palette.inkSoft.color)
        }
    }

    private var volume: some View {
        HStack(spacing: Space.sm) {
            Image(systemName: "speaker.fill").accessibilityHidden(true)
            SliderBar(value: Double(song.volume) / 100, label: "\(card.active?.app.name ?? "Player") volume",
                      spoken: "\(song.volume) percent", step: 0.1) { card.send(.volume(Int(($0 * 100).rounded()))) }
            Text("\(song.volume)")
        }
        .font(.deckMono)
        .foregroundStyle(Palette.inkSoft.color)
    }

    private var controls: some View {
        HStack {
            GlyphButton("Show in \(card.active?.app.name ?? "the player")", icon: "arrow.up.forward.app", size: 14, soft: true) { card.openPlayer() }
            Spacer(minLength: 0)
            GlyphButton("Previous song", icon: "backward.fill", size: large ? 20 : 16) { card.send(.previous) }
            Spacer(minLength: 0)
            GlyphButton(song.isPlaying ? "Pause" : "Play", icon: song.isPlaying ? "pause.fill" : "play.fill", size: large ? 28 : 24) { card.send(.playPause) }
            Spacer(minLength: 0)
            GlyphButton("Next song", icon: "forward.fill", size: large ? 20 : 16) { card.send(.next) }
            Spacer(minLength: 0)
            GlyphButton(card.showsVolume ? "Show the position" : "Change the player’s volume",
                        icon: card.showsVolume ? "clock" : "speaker.wave.2.fill", size: 14, soft: true) { card.showsVolume.toggle() }
        }
    }
}

nonisolated enum Clock {
    static func text(_ seconds: Double) -> String {
        let total = max(0, Int(seconds))
        let rest = String(format: "%02d", total % 60)
        return total >= 3600 ? "\(total / 3600):" + String(format: "%02d", total / 60 % 60) + ":\(rest)" : "\(total / 60):\(rest)"
    }
}
