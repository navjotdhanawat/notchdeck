import NotchCore
import NotchDesign
import NotchServices
import SwiftUI

private func speaker(_ volume: Volume) -> String {
    if volume.isMuted || volume.level == 0 { return "speaker.slash.fill" }
    return volume.level < 0.34 ? "speaker.wave.1.fill" : volume.level < 0.67 ? "speaker.wave.2.fill" : "speaker.wave.3.fill"
}

/// Sixteen steps, like the keys.
struct LevelsRow: View {
    let card: LevelsCard

    var body: some View {
        if card.shown == .volume, let volume = card.volume {
            row(icon: speaker(volume), level: volume.isMuted ? 0 : volume.level)
        } else if card.shown == .brightness, let brightness = card.brightness {
            row(icon: "sun.max.fill", level: brightness)
        }
    }

    private func row(icon: String, level: Double) -> some View {
        HStack(spacing: Space.md) {
            Image(systemName: icon)
                .font(.system(size: 13))
                .foregroundStyle(Palette.ink.color)
                .frame(width: 20)
            HStack(spacing: 2) {
                ForEach(0..<16, id: \.self) { step in
                    // The step a level ends in is filled in part.
                    let fill = min(max(level * 16 - Double(step), 0), 1)
                    Capsule().fill(Palette.wellStrong).overlay { Capsule().fill(Palette.ink.color).opacity(fill) }
                }
            }
            .frame(height: 5)
        }
    }
}

struct LevelsPage: View {
    let card: LevelsCard

    var body: some View {
        if card.volume == nil, card.brightness == nil {
            CardStateView(CardMessage(icon: "slider.horizontal.3", title: "Nothing to adjust",
                                      detail: "These speakers and this display have no level the Mac can change."), accent: card.accent)
        } else {
            VStack(spacing: Space.md) {
                if let volume = card.volume {
                    row(value: volume.isMuted ? 0 : volume.level, label: "Volume of \(volume.device)", change: card.setVolume) {
                        GlyphButton(volume.isMuted ? "Unmute \(volume.device)" : "Mute \(volume.device)", icon: speaker(volume), size: 14) {
                            card.setMuted(!volume.isMuted)
                        }
                    }
                }
                if let brightness = card.brightness {
                    row(value: brightness, label: "Display brightness", change: card.setBrightness) {
                        Image(systemName: "sun.max.fill").font(.system(size: 14)).foregroundStyle(Palette.ink.color).accessibilityHidden(true)
                    }
                }
            }
            .padding(.horizontal, Space.sm)
        }
    }

    private func row(value: Double, label: String, change: @escaping (Double) -> Void, @ViewBuilder icon: () -> some View) -> some View {
        HStack(spacing: Space.md) {
            icon().frame(width: 28)
            SliderBar(value: value, label: label, spoken: LevelsCard.percent(value), step: 1.0 / 16, live: true, height: 8, change: change)
            Text("\(Int((value * 100).rounded()))").font(.deckMono).foregroundStyle(Palette.inkSoft.color).frame(width: 28, alignment: .trailing)
                .accessibilityHidden(true)
        }
    }
}
