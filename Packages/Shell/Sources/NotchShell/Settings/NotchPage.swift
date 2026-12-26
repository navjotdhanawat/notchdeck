import NotchCore
import NotchDesign
import SwiftUI

/// The notch itself: where it shows, its shortcut, and the light and pet every addon uses.
struct NotchPage: View {
    let model: SettingsModel

    var body: some View {
        Form {
            if !model.notch.isEmpty { Section { ForEach(model.notch, id: \.title) { SwitchRow(setting: $0) } } }
            ShortcutSection(model: model, id: Shortcuts.deck, detail: "Opens and closes the deck from any app")
            if model.usesLook { look }
        }
    }

    private var look: some View {
        let effect = model.look.choice.effect
        return Section {
            VStack(alignment: .leading, spacing: Space.sm) {
                Text("Light around the notch")
                HStack(spacing: Space.sm) {
                    ForEach(LightEffect.allCases, id: \.self) { choice($0, isOn: $0 == effect) }
                    choice(nil, isOn: effect == nil)
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Light around the notch")
                Text(effect?.detail ?? "Only the icon and words beside the notch.").font(.callout).foregroundStyle(.secondary)
            }
            .padding(.vertical, Space.xs)
            HStack(spacing: Space.md) {
                PetPicture()
                Toggle(isOn: Binding { model.look.choice.showsPet } set: { model.look.showPet($0) }) {
                    Text("Show the pet")
                    Text("Comes out from behind the notch to listen, ask and cheer")
                }
            }
        } header: { Text("When an addon is working") } footer: {
            Note("Every addon uses these. A light you choose shows around the notch for a moment.")
        }
    }

    private func choice(_ effect: LightEffect?, isOn: Bool) -> some View {
        Button { model.look.choose(effect) } label: {
            VStack(spacing: Space.sm) {
                LightPicture(effect: effect)
                    .overlay { RoundedRectangle(cornerRadius: Radius.row + 4).stroke(isOn ? Color.accentColor : .clear, lineWidth: 3).padding(-4) }
                Text(effect?.title ?? "Off").font(.callout).fontWeight(isOn ? .semibold : .regular)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(effect?.title ?? "Off")
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

extension LightEffect {
    var title: String {
        switch self {
        case .aurora: "Aurora"
        case .trace: "Trace"
        case .ripple: "Ripple"
        case .screenEdge: "Screen Edge"
        }
    }
    var detail: String {
        switch self {
        case .aurora: "A soft glow that breathes."
        case .trace: "A light that runs along the edge."
        case .ripple: "Rings that spread from the notch."
        case .screenEdge: "A glow around the whole display."
        }
    }
}

/// A small display with its notch, to draw on.
private struct TinyDisplay<Content: View>: View {
    let width: CGFloat, height: CGFloat
    @ViewBuilder let content: Content

    var body: some View {
        ZStack(alignment: .top) {
            LinearGradient(colors: [Palette.displayTop.color, Palette.displayBottom.color], startPoint: .top, endPoint: .bottom)
            content
            UnevenRoundedRectangle(bottomLeadingRadius: 4, bottomTrailingRadius: 4).fill(Palette.deck.color).frame(width: 34, height: 11)
        }
        .frame(width: width, height: height)
        .clipShape(.rect(cornerRadius: Radius.row))
        .accessibilityHidden(true)
    }
}

/// What an effect looks like, standing still.
private struct LightPicture: View {
    let effect: LightEffect?
    private let blue = Accent.blue.color
    private var sweep: LinearGradient { LinearGradient(colors: [Accent.lilac.color, blue], startPoint: .leading, endPoint: .trailing) }

    var body: some View {
        TinyDisplay(width: 80, height: 52) {
            switch effect {
            case .aurora?: Ellipse().fill(sweep).frame(width: 60, height: 30).blur(radius: 7).offset(y: -5)
            case .trace?:
                UnevenRoundedRectangle(bottomLeadingRadius: 6, bottomTrailingRadius: 6)
                    .stroke(LinearGradient(colors: [blue.opacity(0), blue, .white], startPoint: .leading, endPoint: .trailing), lineWidth: 2.5)
                    .frame(width: 38, height: 13)
            case .ripple?:
                ForEach([1.0, 1.5, 2.0], id: \.self) { ring in
                    UnevenRoundedRectangle(bottomLeadingRadius: 6 * ring, bottomTrailingRadius: 6 * ring)
                        .stroke(blue.opacity(1.15 - ring / 2.2), lineWidth: 1.5).frame(width: 26 + 18 * ring, height: 5 + 9 * ring)
                }
            case .screenEdge?: RoundedRectangle(cornerRadius: Radius.row).stroke(sweep, lineWidth: 6).blur(radius: 3)
            case nil: EmptyView()
            }
        }
    }
}

private struct PetPicture: View {
    var body: some View {
        TinyDisplay(width: 56, height: 44) {
            Capsule().fill(Palette.deck.color).frame(width: 9, height: 20).offset(y: 6)
            Circle().fill(Palette.deck.color).frame(width: 20).offset(y: 16)
            HStack(spacing: 2) {
                ForEach(0..<2, id: \.self) { _ in
                    Ellipse().fill(Palette.ink.color).frame(width: 5, height: 7).overlay { Circle().fill(Palette.deck.color).frame(width: 3) }
                }
            }
            .offset(y: 22)
        }
    }
}
