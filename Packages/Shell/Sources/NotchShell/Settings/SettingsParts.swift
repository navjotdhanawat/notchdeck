import AppKit
import NotchCore
import NotchDesign
import SwiftUI

/// A card's icon on its accent.
struct Tile: View {
    let icon: String
    let color: Color
    let size: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: size / 4, style: .continuous).fill(color.gradient)
            .overlay { Image(systemName: icon).font(.system(size: size / 2, weight: .semibold)).foregroundStyle(Palette.inkOnAccent.color) }
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// A title with a line under it, and the control in the middle of the row's height.
struct SettingRowStyle: LabeledContentStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: Space.md) {
            VStack(alignment: .leading, spacing: 2) {
                Group(subviews: configuration.label) { parts in
                    ForEach(Array(parts.enumerated()), id: \.offset) { index, part in
                        if index == 0 { part } else { part.font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
                    }
                }
            }
            Spacer(minLength: Space.md)
            configuration.content.foregroundStyle(.secondary)
        }
    }
}

/// A small switch, so the card's own switch at the top of its page is the large one.
struct SettingSwitchStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        LabeledContent {
            Toggle(isOn: configuration.$isOn) { configuration.label }.labelsHidden().toggleStyle(.switch).controlSize(.mini)
        } label: { configuration.label }
    }
}

struct SwitchRow: View {
    let setting: SettingSwitch
    @State private var isOn = false

    var body: some View {
        Toggle(isOn: Binding { isOn } set: { isOn = setting.set($0) }) {
            Text(setting.title)
            if let detail = setting.detail { Text(detail) }
        }
        .onAppear { isOn = setting.isOn() }
    }
}

struct CardSwitch: View {
    let registry: CardRegistry
    let card: any NotchCard

    var body: some View {
        Toggle(card.title, isOn: Binding { registry.phase(of: card.id).isOn } set: { $0 ? registry.turnOn(card.id) : registry.turnOff(card.id) })
            .labelsHidden()
            .toggleStyle(.switch)
    }
}

/// Words under a section.
struct Note: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading) }
}

/// Something to know or to do, with its icon.
struct NoticeRow<Action: View>: View {
    let icon: String
    let title: String
    let detail: String?
    let action: Action

    init(_ title: String, detail: String? = nil, icon: String = "exclamationmark.triangle.fill", @ViewBuilder action: () -> Action = { EmptyView() }) {
        self.title = title
        self.detail = detail
        self.icon = icon
        self.action = action()
    }

    var body: some View {
        HStack(spacing: Space.md) {
            Image(systemName: icon).foregroundStyle(Palette.caution).frame(width: 20).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let detail { Text(detail).font(.callout).foregroundStyle(.secondary) }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: Space.md)
            action
        }
    }
}

struct KeyCaps: View {
    let shortcut: CardShortcut

    var body: some View {
        HStack(spacing: Space.xs) {
            ForEach(shortcut.symbols, id: \.self) { symbol in
                Text(symbol).font(.system(size: 12, weight: .medium))
                    .padding(.horizontal, symbol.count > 1 ? Space.sm : 0)
                    .frame(minWidth: 24, minHeight: 24)
                    .background(.quaternary, in: .rect(cornerRadius: Radius.key))
            }
        }
        .accessibilityElement()
        .accessibilityLabel(shortcut.label)
    }
}

/// Shows the shortcut, and listens for new keys after Change.
struct ShortcutSection: View {
    let model: SettingsModel
    let id: CardID
    let detail: String
    @State private var recorder = ShortcutRecorder()

    var body: some View {
        if let shortcut = model.shortcuts.shortcut(of: id) {
            Section {
                LabeledContent {
                    HStack(spacing: Space.sm) {
                        if recorder.isOn {
                            Text("Press the new keys")
                                .padding(.horizontal, Space.md).frame(height: 24)
                                .overlay { RoundedRectangle(cornerRadius: Radius.row).strokeBorder(Color.accentColor, lineWidth: 2) }
                            if model.shortcuts.isChanged(id), let standard = model.shortcuts.standard(of: id) {
                                Button("Use \(standard.label)") { recorder.take(standard) }
                            }
                            Button("Cancel") { recorder.stop() }
                        } else {
                            KeyCaps(shortcut: shortcut)
                            Button("Change…") { recorder.start(id, in: model.shortcuts) }.accessibilityLabel("Change the shortcut")
                        }
                    }
                } label: {
                    Text("Shortcut")
                    Text(recorder.isOn ? "Use at least two of ⌃ ⌥ ⌘" : detail)
                }
                if let problem = recorder.problem ?? (recorder.isOn ? nil : model.conflict(of: id)) { NoticeRow(problem) }
            }
            .onDisappear { recorder.stop() }
        }
    }
}

/// Catches the next keys that are pressed in Settings.
@Observable
final class ShortcutRecorder {
    private(set) var isOn = false
    private(set) var problem: String?
    @ObservationIgnored private var monitor: Any?
    @ObservationIgnored private var leaving: (any NSObjectProtocol)?
    @ObservationIgnored private var shortcuts: Shortcuts?
    @ObservationIgnored private var id: CardID = Shortcuts.deck

    func start(_ id: CardID, in shortcuts: Shortcuts) {
        stop()
        self.id = id
        self.shortcuts = shortcuts
        shortcuts.isRecording = true
        isOn = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            MainActor.assumeIsolated { self?.press(event) }
            return nil
        }
        // Another window or app has the keyboard now, or this one was closed.
        leaving = NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.stop() }
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        if let leaving { NotificationCenter.default.removeObserver(leaving) }
        monitor = nil
        leaving = nil
        if isOn { shortcuts?.isRecording = false }
        isOn = false
        problem = nil
    }

    private func press(_ event: NSEvent) {
        guard let shortcut = CardShortcut(event) else { return stop() }
        take(shortcut)
    }

    func take(_ shortcut: CardShortcut) {
        guard shortcut.isAllowed else { problem = "\(shortcut.label) is needed by other apps. Hold at least two of ⌃ ⌥ ⌘."; return }
        if let owner = shortcuts?.change(id, to: shortcut) { problem = "\(owner) already uses \(shortcut.label). Press different keys."; return }
        stop()
    }
}

extension CardShortcut {
    /// `nil` for Escape alone, which cancels.
    init?(_ event: NSEvent) {
        let all: [(NSEvent.ModifierFlags, Modifiers)] = [(.control, .control), (.option, .option), (.shift, .shift), (.command, .command)]
        let held = all.reduce(into: Modifiers()) { if event.modifierFlags.contains($1.0) { $0.insert($1.1) } }
        if event.keyCode == 53, held.isEmpty { return nil }
        self.init(keyCode: UInt32(event.keyCode), key: Self.name(event), modifiers: held)
    }

    private static let names: [UInt16: String] = [
        36: "↩", 48: "⇥", 49: "Space", 51: "⌫", 53: "⎋", 76: "⌤", 115: "↖", 116: "⇞", 117: "⌦", 119: "↘", 121: "⇟", 123: "←", 124: "→", 125: "↓", 126: "↑",
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8", 101: "F9", 109: "F10", 103: "F11", 111: "F12",
        105: "F13", 107: "F14", 113: "F15", 106: "F16", 64: "F17", 79: "F18", 80: "F19", 90: "F20",
    ]
    private static func name(_ event: NSEvent) -> String {
        names[event.keyCode] ?? event.characters(byApplyingModifiers: [])?.uppercased() ?? "?"
    }
}
