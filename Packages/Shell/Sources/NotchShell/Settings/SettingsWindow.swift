import AppKit
import NotchCore
import NotchDesign
import SwiftUI

/// A switch whose state lives outside the shell.
public struct SettingSwitch {
    let title: String
    let detail: String?
    let isOn: () -> Bool
    /// Gives back the state afterwards, which may be unchanged.
    let set: (Bool) -> Bool
    public init(_ title: String, detail: String? = nil, isOn: @escaping () -> Bool, set: @escaping (Bool) -> Bool) {
        self.title = title
        self.detail = detail
        self.isOn = isOn
        self.set = set
    }
}

/// What Settings says about updates, on the General page.
public struct UpdateSettings {
    let version: String
    let lastCheck: () -> Date?
    let daily: SettingSwitch
    let check: AppCommand
    public init(version: String, lastCheck: @escaping () -> Date?, daily: SettingSwitch, check: AppCommand) {
        self.version = version
        self.lastCheck = lastCheck
        self.daily = daily
        self.check = check
    }
}

/// The page Settings shows.
@Observable
final class SettingsPlace {
    enum Page: Hashable { case general, notch, allCards, card(CardID) }
    var page = Page.general
}

public final class SettingsWindow {
    private var window: NSWindow?
    private let model: SettingsModel

    /// - Parameters:
    ///   - general: switches on the General page.
    ///   - notch: switches on the Notch page.
    public init(registry: CardRegistry, shortcuts: Shortcuts? = nil, look: NotchLook = NotchLook(),
                general: [SettingSwitch] = [], notch: [SettingSwitch] = [], updates: UpdateSettings? = nil) {
        model = SettingsModel(registry: registry, shortcuts: shortcuts ?? Shortcuts(registry: registry), look: look,
                              general: general, notch: notch, updates: updates)
    }

    /// Settings is an ordinary window, so opening it does bring the app forward.
    public func show(_ card: CardID? = nil) {
        let window = window ?? make()
        self.window = window
        go(to: card)
        model.shortcuts.checkAgain()
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    /// The page of a card. Without one, Settings is where it was left.
    public func go(to card: CardID?) {
        if let card { model.place.page = .card(card) }
    }
    public func goToNotch() { model.place.page = .notch }
    public func goToAllCards() { model.place.page = .allCards }

    /// The window without showing it, for screenshots.
    public func make() -> NSWindow {
        let host = NSHostingController(rootView: SettingsView(model: model))
        host.sceneBridgingOptions = .all
        let window = NSWindow(contentViewController: host)
        window.title = model.title
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.toolbarStyle = .unified
        window.isReleasedWhenClosed = false
        window.setContentSize(SettingsView.size)
        window.center()
        return window
    }
}

/// Everything the pages read.
@Observable
final class SettingsModel {
    let registry: CardRegistry
    let shortcuts: Shortcuts
    let look: NotchLook
    let place = SettingsPlace()
    @ObservationIgnored let general: [SettingSwitch]
    @ObservationIgnored let notch: [SettingSwitch]
    @ObservationIgnored let updates: UpdateSettings?

    init(registry: CardRegistry, shortcuts: Shortcuts, look: NotchLook, general: [SettingSwitch], notch: [SettingSwitch], updates: UpdateSettings?) {
        self.registry = registry
        self.shortcuts = shortcuts
        self.look = look
        self.general = general
        self.notch = notch
        self.updates = updates
    }

    var title: String {
        switch place.page {
        case .general: "General"
        case .notch: "Notch"
        case .allCards: "All Cards"
        case .card(let id): registry.card(id)?.title ?? "NotchDeck"
        }
    }

    /// Cards that are always there. Addons have a part of their own.
    var cards: [any NotchCard] { registry.cards.filter { !($0 is any AddonCard) } }
    /// Only addons light up the notch and wake the pet.
    var usesLook: Bool { registry.addons.contains { registry.isInstalled($0.id) } }

    /// What a row in the sidebar says at its end.
    enum Status: Equatable {
        case none, off
        case problem(String)
        case size(Int64)
        case installing(Double)
    }

    func status(of id: CardID) -> Status {
        switch registry.phase(of: id) {
        case .installing(let progress): return .installing(progress.fraction)
        case .needsPermission(let need): return .problem("Needs access to \(need.name)")
        case .failed(let reason): return .problem(reason)
        case .off:
            if let addon = registry.card(id) as? any AddonCard, !registry.isInstalled(id) { return .size(addon.downloadSize) }
            return .off
        case .starting, .running: return conflict(of: id).map(Status.problem) ?? .none
        }
    }

    func conflict(of id: CardID) -> String? {
        guard let conflict = shortcuts.conflicts[id], let shortcut = shortcuts.shortcut(of: id) else { return nil }
        return switch conflict {
        case .otherApp: "Another app uses \(shortcut.label) too, so it may not work here. Choose a different shortcut."
        case .macOS: "macOS uses \(shortcut.label) for something else. Choose a different shortcut."
        }
    }
}
