#if DEBUG
import AppKit
import NotchCore
import NotchShell

/// Every page and state of Settings in light and dark, with made-up data. Under a minute.
struct SettingsCheck {
    let folder: URL
    private let report = Report()

    func run() async -> Bool {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        drawAsActive()
        let demo = Demo()
        defer { demo.cleanUp() }
        let registry = CardRegistry(cards: CardCatalog.cards(storage: demo.storage, services: demo.services), storedIn: demo.storage)
        let shortcuts = Shortcuts(registry: registry, storedIn: demo.storage), look = NotchLook(storedIn: demo.storage)
        registry.startCards()
        defer { registry.stopCards() }
        for id in ["clipboard", "calendar", "agents", "media"] as [CardID] { registry.turnOn(id) }
        _ = await until { registry.phase(of: "calendar") == .running && registry.phase(of: "agents") == .running }
        let settings = SettingsWindow(
            registry: registry, shortcuts: shortcuts, look: look,
            general: [SettingSwitch("Open at login", isOn: { true }, set: { $0 })],
            notch: [SettingSwitch("Show on external displays", detail: "Each display gets its own deck", isOn: { true }, set: { $0 })],
            updates: UpdateSettings(version: "1.4.1", lastCheck: { .now.addingTimeInterval(-7200) },
                                    daily: SettingSwitch("Check for updates every day", isOn: { true }, set: { $0 }), check: AppCommand("Check for Updates…") {}))
        let window = settings.make()
        window.animationBehavior = .none
        window.orderFrontRegardless()
        defer { window.close() }

        func shoot(_ name: String) async {
            for (mode, look) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
                window.appearance = NSAppearance(named: look)
                await pause(350)
                Capture.save(window, to: folder.appending(path: "\(name)-\(mode).png"))
            }
        }
        await shoot("general")
        report.context = { "titled \(window.title), pilot \(registry.phase(of: "pilot"))" }
        settings.goToNotch(); await shoot("notch-without-addons")
        settings.goToAllCards(); await shoot("cards")
        for card in registry.cards where card.id != "pilot" && card.id != "hello" { settings.go(to: card.id); await shoot(card.id.rawValue) }
        registry.turnOff("calendar"); settings.go(to: "calendar"); await shoot("calendar-off")
        shortcuts.conflicts = ["clipboard": .otherApp]; settings.go(to: "clipboard"); await shoot("clipboard-taken")
        shortcuts.conflicts = [:]
        settings.go(to: "pilot"); await shoot("pilot-1-before")
        registry.turnOn("pilot"); await pause(1200); await shoot("pilot-2-installing")
        report.check("the addon is installed from its page", await until(20) { registry.phase(of: "pilot") == .running })
        await shoot("pilot-3-installed")
        settings.goToNotch(); await shoot("notch")

        // Undo, and the lines of a change, by clicking what the owner would.
        settings.go(to: "clipboard"); await pause(400)
        window.click(at: 730, fromTop: 262); await shoot("clipboard-undo")
        settings.go(to: "agents"); await pause(400)
        window.click(at: 725, fromTop: 336)
        report.check("connecting shows its lines in a sheet first", await until { window.attachedSheet != nil })
        await pause(500); await shoot("agents-connect")
        if let sheet = window.attachedSheet { sheet.cancelOperation(nil); window.endSheet(sheet) }

        look.choose(.ripple); look.showPet(false)
        let kept = NotchLook(storedIn: demo.storage)
        report.check("the light and the pet are kept", kept.choice.effect == .ripple && !kept.choice.showsPet)
        _ = shortcuts.change("clipboard", to: CardShortcut(keyCode: 8, key: "C", modifiers: [.control, .command]))
        report.check("and so is a shortcut", Shortcuts(registry: registry, storedIn: demo.storage).shortcut(of: "clipboard")?.label == "⌃⌘C")
        return report.passed
    }

    /// Settings is looked at as the front window. Here it is drawn like one, without taking the keyboard from anyone.
    private func drawAsActive() {
        let always: @convention(block) (AnyObject) -> Bool = { _ in true }
        for name in ["isKeyWindow", "isMainWindow", "hasKeyAppearance", "hasMainAppearance", "_hasActiveAppearance"] {
            if let method = class_getInstanceMethod(NSWindow.self, NSSelectorFromString(name)) { method_setImplementation(method, imp_implementationWithBlock(always)) }
        }
        if let method = class_getInstanceMethod(NSApplication.self, NSSelectorFromString("isActive")) { method_setImplementation(method, imp_implementationWithBlock(always)) }
    }
}
#endif
