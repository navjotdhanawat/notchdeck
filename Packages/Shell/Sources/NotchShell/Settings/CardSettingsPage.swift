import AppKit
import NotchCore
import NotchDesign
import SwiftUI

/// One card or addon: what it is, whether it is on, and what it lets the owner change.
struct CardSettingsPage: View {
    let model: SettingsModel
    let card: any NotchCard
    @State private var asksToUninstall = false

    private var registry: CardRegistry { model.registry }
    private var phase: CardPhase { registry.phase(of: card.id) }
    private var addon: (any AddonCard)? { card as? any AddonCard }
    private var isInstalled: Bool { registry.isInstalled(card.id) }

    var body: some View {
        Form {
            header
            if isInstalled { installed } else { notInstalled }
        }
        .confirmationDialog("Uninstall \(card.title)?", isPresented: $asksToUninstall) {
            Button("Uninstall", role: .destructive) { registry.uninstall(card.id) }
        } message: {
            Text("This removes its download of \(size). You can install it again.")
        }
    }

    private var size: String { (addon?.downloadSize ?? 0).formatted(.byteCount(style: .file)) }

    // MARK: Header

    private var header: some View {
        Section {
            HStack(spacing: Space.lg) {
                Tile(icon: card.icon, color: card.accent, size: 48)
                VStack(alignment: .leading, spacing: Space.xs) {
                    Text(card.title).font(.title2.weight(.semibold)).accessibilityAddTraits(.isHeader)
                    Text(card.summary).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: Space.md)
                if isInstalled { CardSwitch(registry: registry, card: card).controlSize(.regular) } else { install }
            }
            .padding(.vertical, Space.xs)
        } footer: {
            if let note { Note(note) }
        }
    }

    @ViewBuilder private var install: some View {
        if phase == .off {
            Button("Install") { registry.turnOn(card.id) }.buttonStyle(.borderedProminent).controlSize(.large)
        } else {
            Button("Cancel") { registry.turnOff(card.id) }.controlSize(.large)
            if case .failed = phase { Button("Try Again") { registry.retry(card.id) }.buttonStyle(.borderedProminent).controlSize(.large) }
        }
    }

    private var note: String? {
        guard isInstalled else { return nil }
        if phase == .off { return "\(card.title) is off and runs nothing. Turn it on to see its settings." }
        let isEmpty = phase == .running && !CardPart.hasSettings(card) && card.shortcut == nil && addon == nil
        return isEmpty ? "There is nothing to set up. It works as long as it is on." : nil
    }

    // MARK: Below it

    @ViewBuilder private var installed: some View {
        switch phase {
        case .off: access
        case .needsPermission(let need):
            Section {
                NoticeRow("Needs access to \(need.name)", detail: need.reason, icon: "lock.fill") {
                    Button(need.isDenied ? "Open System Settings" : "Allow Access") {
                        if need.isDenied, let url = need.settingsURL { NSWorkspace.shared.open(url) } else { registry.retry(card.id) }
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        case .failed(let reason):
            Section { NoticeRow("\(card.title) is not running", detail: reason) { Button("Try Again") { registry.retry(card.id) } } }
        case .installing, .starting, .running: EmptyView()
        }
        if phase.isOn { ShortcutSection(model: model, id: card.id, detail: card.shortcutDetail) }
        if phase == .running { CardPart.settings(card) }
        if addon != nil {
            if phase.isOn {
                Section {
                    LabeledContent { Button("Open Notch Settings") { model.place.page = .notch } } label: {
                        Text("Light and pet")
                        Text(look)
                    }
                }
            }
            Section {
                LabeledContent { Button("Uninstall…") { asksToUninstall = true } } label: {
                    Text("Download")
                    Text("\(size) on this Mac")
                }
            }
        }
    }

    private var look: String {
        let choice = model.look.choice
        return "\(choice.effect?.title ?? "No light"), \(choice.showsPet ? "with" : "without") the pet"
    }

    @ViewBuilder private var notInstalled: some View {
        switch phase {
        case .installing(let progress):
            Section {
                VStack(alignment: .leading, spacing: Space.sm) {
                    HStack {
                        Text(progress.step)
                        Spacer()
                        Text(progress.fraction.formatted(.percent.precision(.fractionLength(0)))).foregroundStyle(.secondary).monospacedDigit()
                    }
                    ProgressView(value: progress.fraction).accessibilityLabel("Installing \(card.title)")
                    Text("You can close Settings. \(card.title) turns on when it is ready.").font(.callout).foregroundStyle(.secondary)
                }
                .padding(.vertical, Space.xs)
            }
        case .failed(let reason):
            Section { NoticeRow("\(card.title) was not installed", detail: "\(reason) Try Again starts from the beginning.") }
        case .off, .needsPermission, .starting, .running:
            Section {
                LabeledContent("Download", value: "\(size), once")
                if let shortcut = model.shortcuts.shortcut(of: card.id) { LabeledContent("Shortcut") { KeyCaps(shortcut: shortcut) } }
            } header: { Text("Before you install") } footer: {
                Note("You can uninstall \(card.title) at any time. That removes the download again.")
            }
            access
        }
    }

    /// What macOS will ask for, with the reason, before it does.
    @ViewBuilder private var access: some View {
        if !card.requiredPermissions.isEmpty {
            Section {
                ForEach(card.requiredPermissions, id: \.name) { need in
                    LabeledContent { EmptyView() } label: {
                        Text(need.name)
                        Text(need.reason)
                    }
                }
            } header: { Text("Access it needs") } footer: {
                Note("macOS asks you when you turn \(card.title) on.")
            }
        }
    }
}
