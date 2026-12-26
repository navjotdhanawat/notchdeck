import AppKit
import NotchCore
import NotchDesign
import SwiftUI

/// A switch whose state lives outside the shell.
public struct SettingSwitch {
    let title: String
    let isOn: () -> Bool
    /// Gives back the state afterwards, which may be unchanged.
    let set: (Bool) -> Bool
    public init(_ title: String, isOn: @escaping () -> Bool, set: @escaping (Bool) -> Bool) {
        self.title = title
        self.isOn = isOn
        self.set = set
    }
}

/// One list of cards: turn them on or off, reorder them, and change what each one offers.
private struct SwitchRow: View {
    let setting: SettingSwitch
    @State private var isOn = false
    var body: some View {
        Toggle(setting.title, isOn: Binding { isOn } set: { isOn = setting.set($0) }).onAppear { isOn = setting.isOn() }
    }
}

/// Where Settings should scroll to.
@Observable
final class SettingsPlace {
    enum Spot: Hashable { case top, cards, addons, card(CardID) }
    /// Counts up, so asking for the same spot twice scrolls there twice.
    private(set) var asked = 0
    private(set) var spot = Spot.top
    func go(to spot: Spot) { self.spot = spot; asked += 1 }
}

public struct SettingsView: View {
    let registry: CardRegistry
    let switches: [SettingSwitch]
    let commands: [AppCommand]
    let place: SettingsPlace
    @State private var position = ScrollPosition()

    public var body: some View {
        ScrollViewReader { reader in
            form
                .scrollPosition($position)
                .onChange(of: place.asked) {
                    // The first heading has room above it, so the top is the edge and not that heading.
                    if place.spot == .top { position.scrollTo(edge: .top) } else { reader.scrollTo(place.spot, anchor: .top) }
                }
                .task {
                    // A new window is at the top already, and has no rows to scroll to before it was laid out.
                    guard place.spot != .top else { return }
                    try? await Task.sleep(for: .milliseconds(50))
                    reader.scrollTo(place.spot, anchor: .top)
                }
        }
    }

    private var form: some View {
        Form {
            if !switches.isEmpty || !commands.isEmpty {
                Section {
                    ForEach(switches, id: \.title) { SwitchRow(setting: $0) }
                    ForEach(commands, id: \.title) { Button($0.title, action: $0.run) }
                } header: { Text("General") }
            }
            Section {
                List {
                    ForEach(registry.installedCards, id: \.id) { card in CardRow(registry: registry, card: card) }
                        .onMove { from, to in
                            guard let index = from.first else { return }
                            registry.move(registry.installedCards[index].id, to: to > index ? to - 1 : to)
                        }
                }
                .frame(height: CGFloat(registry.installedCards.count) * 52)
                .scrollDisabled(true)
            } header: {
                Text("Cards").id(SettingsPlace.Spot.cards)
            } footer: {
                Text("Drag to change the order. A card that is off runs nothing.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if !registry.addons.isEmpty {
                Section {
                    ForEach(registry.addons, id: \.id) { addon in AddonRow(registry: registry, addon: addon) }
                } header: {
                    Text("Addons").id(SettingsPlace.Spot.addons)
                } footer: {
                    Text("An addon downloads what it needs when you install it. Uninstall removes that again.")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            ForEach(registry.runningCards.filter { CardPart.hasSettings($0) }, id: \.id) { card in
                Section { CardPart.settings(card) } header: { Text(card.title).id(SettingsPlace.Spot.card(card.id)) }
            }
        }
        .formStyle(.grouped)
        .frame(width: 480)
        .frame(minHeight: 360, maxHeight: 640)
    }
}

private struct CardRow: View {
    let registry: CardRegistry
    let card: any NotchCard

    var body: some View {
        let phase = registry.phase(of: card.id)
        HStack(spacing: Space.md) {
            Image(systemName: card.icon).foregroundStyle(.secondary).frame(width: 20).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(card.title)
                Text(detail(phase)).font(.callout).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            if case .failed = phase { Button("Try Again") { registry.retry(card.id) } }
            if case .needsPermission(let need) = phase {
                Button(need.isDenied ? "Open System Settings" : "Allow Access") {
                    if need.isDenied, let url = need.settingsURL { NSWorkspace.shared.open(url) } else { registry.retry(card.id) }
                }
            }
            Toggle(card.title, isOn: Binding(
                get: { phase.isOn },
                set: { $0 ? registry.turnOn(card.id) : registry.turnOff(card.id) }))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
        }
        .frame(height: 40)
        .contextMenu {
            Button("Move Up") { move(-1) }.disabled(index == 0)
            Button("Move Down") { move(1) }.disabled(index == registry.installedCards.count - 1)
        }
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: "Move Up") { move(-1) }
        .accessibilityAction(named: "Move Down") { move(1) }
    }

    private var index: Int { registry.installedCards.firstIndex { $0.id == card.id } ?? 0 }
    private func move(_ delta: Int) { registry.move(card.id, to: index + delta) }

    private func detail(_ phase: CardPhase) -> String {
        switch phase {
        case .needsPermission(let need): "Needs access to \(need.name)"
        case .failed(let reason): reason
        case .off, .installing, .starting, .running: card.summary
        }
    }
}

/// Install, how far it is, or Uninstall. Whether the card is on is in the list above.
private struct AddonRow: View {
    let registry: CardRegistry
    let addon: any AddonCard
    @State private var asksToUninstall = false

    var body: some View {
        let phase = registry.phase(of: addon.id), installed = registry.isInstalled(addon.id)
        HStack(spacing: Space.md) {
            Image(systemName: addon.icon).foregroundStyle(.secondary).frame(width: 20).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(addon.title)
                Text(detail(phase, installed)).font(.callout).foregroundStyle(.secondary).lineLimit(2)
                if case .installing(let progress) = phase {
                    ProgressView(value: progress.fraction).accessibilityLabel("Installing \(addon.title)")
                }
            }
            Spacer()
            if installed {
                Button("Uninstall…") { asksToUninstall = true }
            } else if phase == .off {
                Button("Install") { registry.turnOn(addon.id) }
            } else {
                if case .failed = phase { Button("Try Again") { registry.retry(addon.id) } }
                Button("Cancel") { registry.turnOff(addon.id) }
            }
        }
        .confirmationDialog("Uninstall \(addon.title)?", isPresented: $asksToUninstall) {
            Button("Uninstall", role: .destructive) { registry.uninstall(addon.id) }
        } message: {
            Text("This removes its download. You can install it again.")
        }
    }

    private func detail(_ phase: CardPhase, _ installed: Bool) -> String {
        switch phase {
        case .installing(let progress): progress.step
        case .failed(let reason): reason
        case .off, .starting, .running, .needsPermission:
            installed ? "Installed" : "\(addon.summary) \(addon.downloadSize.formatted(.byteCount(style: .file))) download."
        }
    }
}

public final class SettingsWindow {
    private var window: NSWindow?
    private let registry: CardRegistry
    private let switches: [SettingSwitch]
    private let commands: [AppCommand]
    private let place = SettingsPlace()
    public init(registry: CardRegistry, switches: [SettingSwitch] = [], commands: [AppCommand] = []) {
        self.registry = registry
        self.switches = switches
        self.commands = commands
    }

    /// Settings is an ordinary window, so opening it does bring the app forward.
    public func show(_ card: CardID? = nil) {
        let window = window ?? make()
        self.window = window
        go(to: card)
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    /// A card without settings of its own is found in the list of cards.
    public func go(to card: CardID?) {
        guard let card else { return place.go(to: .top) }
        let hasSettings = registry.runningCards.contains { $0.id == card && CardPart.hasSettings($0) }
        place.go(to: hasSettings ? .card(card) : registry.isInstalled(card) ? .cards : .addons)
    }

    /// The window without showing it, for screenshots.
    public func make() -> NSWindow {
        let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(registry: registry, switches: switches, commands: commands, place: place)))
        window.title = "NotchDeck Settings"
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.isReleasedWhenClosed = false
        window.center()
        return window
    }
}
