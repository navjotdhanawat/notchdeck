#if DEBUG
import NotchCore
import NotchDesign
import NotchServices
import SwiftUI

extension PilotCard.Stage {
    var title: String {
        switch self {
        case .idle: "Pilot"
        case .listening: "Listening"
        case .thinking: "Thinking"
        case .working: "Working"
        case .asking: "Needs you"
        case .finished: "Done"
        }
    }
    var icon: String {
        switch self {
        case .idle, .listening: "waveform"
        case .thinking: "ellipsis"
        case .working: "cursorarrow.click.2"
        case .asking: "hand.raised.fill"
        case .finished: "checkmark"
        }
    }
    /// The same as the light around the notch.
    var color: Swatch {
        switch self {
        case .idle: Accent.rose
        case .listening: Accent.blue
        case .thinking: Accent.lilac
        case .working: Accent.teal
        case .asking: Accent.amber
        case .finished: Accent.green
        }
    }
}

struct PilotPage: View {
    let card: PilotCard

    var body: some View {
        if card.stage == .idle { PilotExamples(card: card) } else { PilotSession(card: card) }
    }
}

private struct PilotExamples: View {
    let card: PilotCard

    var body: some View {
        VStack(alignment: .leading, spacing: Space.sm) {
            HStack {
                Text("What should Pilot do?").font(.deckHeadline).foregroundStyle(Palette.ink.color)
                Spacer()
                Button("Listen") { card.begin(nil) }
                    .buttonStyle(PillButtonStyle())
                    .help("Listen (⌃⌥P)")
            }
            ForEach(card.examples, id: \.self) { example in
                Button { card.begin(example) } label: {
                    HStack(spacing: Space.sm) {
                        Image(systemName: "text.quote").foregroundStyle(card.accent).accessibilityHidden(true)
                        Text(example).foregroundStyle(Palette.ink.color).lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .font(.deckBody)
                    .padding(.horizontal, Space.md)
                    .frame(height: 28)
                    .well(radius: Radius.row)
                }
                .buttonStyle(PressButtonStyle(scale: 0.98))
                .help("Try this example")
            }
        }
        .frame(maxHeight: .infinity)
    }
}

private struct PilotSession: View {
    let card: PilotCard

    var body: some View {
        VStack(alignment: .leading, spacing: Space.md) {
            HStack(spacing: Space.md) {
                Image(systemName: card.stage.icon)
                    .font(.deckHeadline)
                    .foregroundStyle(card.stage.color.color)
                    .frame(width: 36, height: 36)
                    .background(card.stage.color.color.opacity(0.14), in: Circle())
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(card.stage.title).font(.deckHeadline).foregroundStyle(Palette.ink.color)
                    Text(card.request.isEmpty ? "Say what you need." : "“\(card.request)”")
                        .font(.deckBody).foregroundStyle(Palette.inkSoft.color).lineLimit(1)
                }
                .accessibilityElement(children: .combine)
                Spacer(minLength: Space.sm)
                if card.isBusy {
                    Button("Stop") { card.cancel() }.buttonStyle(PillButtonStyle(prominent: false)).help("Stop (⌃⌥P)")
                } else {
                    Button("New Request") { card.cancel() }.buttonStyle(PillButtonStyle())
                }
            }
            if case .asking(let question) = card.stage {
                PilotAsk(card: card, question: question)
            } else {
                PilotSteps(card: card)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

private struct PilotAsk: View {
    let card: PilotCard
    let question: PilotQuestion

    var body: some View {
        HStack(spacing: Space.sm) {
            VStack(alignment: .leading, spacing: 2) {
                Text(question.title).font(.deckTitle).foregroundStyle(Palette.ink.color)
                Text(question.detail).font(.deckBody).foregroundStyle(Palette.inkSoft.color).lineLimit(2)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: Space.sm)
            Button("Not Now") { card.answer(false) }.buttonStyle(PillButtonStyle(prominent: false))
            Button(question.yes) { card.answer(true) }.buttonStyle(PillButtonStyle())
        }
        .padding(Space.md)
        .well()
    }
}

private struct PilotSteps: View {
    let card: PilotCard

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            ForEach(Array(card.steps.enumerated()), id: \.offset) { index, step in
                let current = card.stage == .working && index == card.steps.count - 1
                HStack(spacing: Space.sm) {
                    Image(systemName: current ? "circle.dotted" : "checkmark")
                        .foregroundStyle((current ? card.stage.color : Palette.inkSoft).color)
                        .frame(width: 14)
                        .accessibilityLabel(current ? "Now" : "Done")
                    Text(step).foregroundStyle((current ? Palette.ink : Palette.inkSoft).color)
                }
                .font(.deckCaption)
                .accessibilityElement(children: .combine)
            }
            if case .finished(let result) = card.stage {
                Text("\(result) This was a demo: nothing was opened or changed.")
                    .font(.deckCaptionStrong).foregroundStyle(Palette.ink.color)
            }
        }
    }
}

struct PilotCompact: View {
    let card: PilotCard
    let slot: CompactSlot

    var body: some View {
        let color = card.stage.color
        switch slot {
        case .leading:
            Image(systemName: card.stage.icon).font(.deckCaptionStrong).foregroundStyle(color.color).frame(width: 20)
        case .trailing:
            switch card.stage {
            case .listening: Waveform(color: color, playing: true)
            case .working: Text("\(card.steps.count)").font(.deckMono).foregroundStyle(color.color)
            case .idle, .thinking, .asking, .finished: EmptyView()
            }
        case .below:
            if case .asking(let question) = card.stage {
                HStack(spacing: Space.sm) {
                    Image(systemName: card.stage.icon).foregroundStyle(color.color)
                    Text(question.title).foregroundStyle(Palette.ink.color).lineLimit(1).minimumScaleFactor(0.85)
                }
                .font(.deckTitle)
            }
        }
    }
}

struct PilotStrip: View {
    let card: PilotCard
    let side: StripSide

    var body: some View {
        if side == .leading {
            Text("Demo")
                .font(.deckCaptionStrong)
                .foregroundStyle(Palette.inkSoft.color)
                .padding(.horizontal, Space.sm)
                .frame(height: 20)
                .background(Palette.well, in: Capsule())
                .help("Pilot plays examples. It does not listen, and it opens nothing.")
        }
    }
}

struct PilotSettingsView: View {
    let card: PilotCard

    var body: some View {
        Picker("Light around the notch", selection: Binding { card.settingsData.effect } set: { card.choose($0) }) {
            ForEach(LightEffect.allCases, id: \.self) { Text($0.title).tag(Optional($0)) }
            Divider()
            Text("Off").tag(LightEffect?.none)
        }
        if let effect = card.settingsData.effect {
            LabeledContent(effect.detail) { Button("Show") { card.choose(effect) }.help("Show this light around the notch") }
                .foregroundStyle(.secondary)
        }
        Toggle("Show the pet while Pilot is awake", isOn: Binding { card.settingsData.showsPet } set: { card.showPet($0) })
        LabeledContent("Listen, or stop", value: card.shortcut?.label ?? "")
    }
}

private extension LightEffect {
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
#endif
