import AppKit
import NotchCore
import NotchDesign
import SwiftUI

/// The sidebar and one page beside it.
struct SettingsView: View {
    static let size = CGSize(width: 780, height: 456)
    @Bindable var model: SettingsModel

    var body: some View {
        NavigationSplitView {
            // Only a click changes the page: an empty selection would leave nothing to look at.
            List(selection: Binding { Optional(model.place.page) } set: { if let page = $0 { model.place.page = page } }) {
                row(.general, "General", icon: "gearshape.fill")
                row(.notch, "Notch", icon: "macbook") { problem(model.conflict(of: Shortcuts.deck)) }
                Section("Cards") {
                    row(.allCards, "All Cards", icon: "rectangle.stack.fill")
                    ForEach(model.cards, id: \.id) { cardRow($0) }
                }
                if !model.registry.addons.isEmpty {
                    Section("Addons") { ForEach(model.registry.addons, id: \.id) { cardRow($0) } }
                }
            }
            .frame(minWidth: 224)
            .toolbar(removing: .sidebarToggle)
            .navigationSplitViewColumnWidth(min: 224, ideal: 224, max: 224)
        } detail: {
            page
                .formStyle(.grouped)
                .labeledContentStyle(SettingRowStyle())
                .toggleStyle(SettingSwitchStyle())
                .navigationTitle(model.title)
        }
        .frame(width: Self.size.width, height: Self.size.height)
    }

    @ViewBuilder private var page: some View {
        switch model.place.page {
        case .general: GeneralPage(model: model)
        case .notch: NotchPage(model: model)
        case .allCards: AllCardsPage(model: model)
        // Each card starts at the top, with nothing left of the one before.
        case .card(let id): if let card = model.registry.card(id) { CardSettingsPage(model: model, card: card).id(id) }
        }
    }

    private func row(_ page: SettingsPlace.Page, _ title: String, icon: String, color: Color = Palette.plainTile.color,
                     @ViewBuilder status: () -> some View = { EmptyView() }) -> some View {
        HStack(spacing: Space.sm) {
            Tile(icon: icon, color: color, size: 20)
            Text(title).lineLimit(1)
            Spacer(minLength: Space.xs)
            status()
        }
        .tag(page)
        .accessibilityElement(children: .combine)
    }

    private func cardRow(_ card: any NotchCard) -> some View {
        row(.card(card.id), card.title, icon: card.icon, color: card.accent) {
            switch model.status(of: card.id) {
            case .none: EmptyView()
            case .off: Text("Off").font(.callout)
            case .problem(let text): problem(text)
            case .size(let bytes): Text(bytes.formatted(.byteCount(style: .file))).font(.callout).accessibilityLabel("Not installed")
            case .installing(let fraction):
                ProgressView(value: fraction).progressViewStyle(.circular).controlSize(.mini).accessibilityLabel("Installing")
            }
        }
        .contextMenu { CardMenu(registry: model.registry, card: card) }
    }

    @ViewBuilder private func problem(_ text: String?) -> some View {
        if let text { ProblemSign(text: text) }
    }
}

private struct ProblemSign: View {
    @Environment(\.backgroundProminence) private var prominence
    let text: String

    var body: some View {
        Image(systemName: "exclamationmark.triangle.fill")
            // On the blue of a selected row only white stands out.
            .foregroundStyle(prominence == .increased ? AnyShapeStyle(.primary) : AnyShapeStyle(Palette.caution))
            .help(text)
            .accessibilityLabel(text)
    }
}

/// On, off and the order, without opening the card's page.
struct CardMenu: View {
    let registry: CardRegistry
    let card: any NotchCard

    var body: some View {
        if registry.isInstalled(card.id) {
            if registry.phase(of: card.id).isOn {
                Button("Turn Off") { registry.turnOff(card.id) }
            } else {
                Button("Turn On") { registry.turnOn(card.id) }
            }
            Divider()
            Button("Move Up") { move(-1) }.disabled(index == 0)
            Button("Move Down") { move(1) }.disabled(index == registry.installedCards.count - 1)
        }
    }

    private var index: Int { registry.installedCards.firstIndex { $0.id == card.id } ?? 0 }
    func move(_ delta: Int) { registry.move(card.id, to: index + delta) }
}

private struct GeneralPage: View {
    let model: SettingsModel

    var body: some View {
        Form {
            Section { ForEach(model.general, id: \.title) { SwitchRow(setting: $0) } }
            if let updates = model.updates {
                Section("Updates") {
                    SwitchRow(setting: updates.daily)
                    LabeledContent {
                        Button(updates.check.title, action: updates.check.run)
                    } label: {
                        Text("NotchDeck \(updates.version)")
                        if let last = updates.lastCheck() {
                            Text("Last checked \(last.formatted(.relative(presentation: .named)))")
                        }
                    }
                }
            }
        }
    }
}

private struct AllCardsPage: View {
    let model: SettingsModel
    private static let rowHeight: CGFloat = 44

    var body: some View {
        let registry = model.registry, cards = registry.installedCards
        Form {
            Section {
                // Rows of a form cannot be dragged, rows of a list can.
                List {
                    ForEach(cards, id: \.id) { row($0) }
                        .onMove { from, to in
                            guard let index = from.first else { return }
                            registry.move(cards[index].id, to: to > index ? to - 1 : to)
                        }
                }
                .frame(height: CGFloat(cards.count) * Self.rowHeight)
                .scrollDisabled(true)
            } footer: {
                Note("Drag to change the order in the deck. A card that is off runs nothing.")
            }
        }
    }

    private func row(_ card: any NotchCard) -> some View {
        let menu = CardMenu(registry: model.registry, card: card)
        return HStack(spacing: Space.md) {
            Image(systemName: "line.3.horizontal").foregroundStyle(.secondary).accessibilityHidden(true)
            Tile(icon: card.icon, color: card.accent, size: 24)
            Text(card.title)
            Spacer(minLength: Space.md)
            CardSwitch(registry: model.registry, card: card).controlSize(.mini)
        }
        .frame(height: Self.rowHeight - Space.sm)
        .contextMenu { menu }
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: "Move Up") { menu.move(-1) }
        .accessibilityAction(named: "Move Down") { menu.move(1) }
    }
}
