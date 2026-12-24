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

public struct SettingsView: View {
    let registry: CardRegistry
    let switches: [SettingSwitch]
    let commands: [AppCommand]

    public init(registry: CardRegistry, switches: [SettingSwitch] = [], commands: [AppCommand] = []) {
        self.registry = registry
        self.switches = switches
        self.commands = commands
    }

    public var body: some View {
        Form {
            if !switches.isEmpty || !commands.isEmpty {
                Section {
                    ForEach(switches, id: \.title) { SwitchRow(setting: $0) }
                    ForEach(commands, id: \.title) { Button($0.title, action: $0.run) }
                }
            }
            Section {
                List {
                    ForEach(registry.cards, id: \.id) { card in CardRow(registry: registry, card: card) }
                        .onMove { from, to in
                            guard let index = from.first else { return }
                            registry.move(registry.cards[index].id, to: to > index ? to - 1 : to)
                        }
                }
                .frame(height: CGFloat(registry.cards.count) * 52)
                .scrollDisabled(true)
            } header: {
                Text("Cards")
            } footer: {
                Text("Drag to change the order. A card that is off runs nothing.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            ForEach(registry.runningCards.filter { CardPart.hasSettings($0) }, id: \.id) { card in
                Section(card.title) { CardPart.settings(card) }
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
            Button("Move Down") { move(1) }.disabled(index == registry.cards.count - 1)
        }
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: "Move Up") { move(-1) }
        .accessibilityAction(named: "Move Down") { move(1) }
    }

    private var index: Int { registry.cards.firstIndex { $0.id == card.id } ?? 0 }
    private func move(_ delta: Int) { registry.move(card.id, to: index + delta) }

    private func detail(_ phase: CardPhase) -> String {
        switch phase {
        case .needsPermission(let need): "Needs access to \(need.name)"
        case .failed(let reason): reason
        case .off, .starting, .running: card.summary
        }
    }
}

public final class SettingsWindow {
    private var window: NSWindow?
    private let registry: CardRegistry
    private let switches: [SettingSwitch]
    private let commands: [AppCommand]
    public init(registry: CardRegistry, switches: [SettingSwitch] = [], commands: [AppCommand] = []) {
        self.registry = registry
        self.switches = switches
        self.commands = commands
    }

    /// Settings is an ordinary window, so opening it does bring the app forward.
    public func show() {
        let window = window ?? make()
        self.window = window
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    /// The window without showing it, for screenshots.
    public func make() -> NSWindow {
        let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(registry: registry, switches: switches, commands: commands)))
        window.title = "NotchDeck Settings"
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.isReleasedWhenClosed = false
        window.center()
        return window
    }
}
