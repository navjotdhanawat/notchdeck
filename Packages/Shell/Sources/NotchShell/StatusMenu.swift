import AppKit
import NotchCore

/// The menu bar item: everything the deck can do, reachable without the notch.
public final class StatusMenu: NSObject, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let registry: CardRegistry
    private let shell: DeckShell
    private let extras: [Extra]

    /// A command of the app that has nothing to do with the deck.
    public struct Extra {
        let title: String, run: () -> Void
        public init(_ title: String, run: @escaping () -> Void) { self.title = title; self.run = run }
    }

    public init(registry: CardRegistry, shell: DeckShell, extras: [Extra] = []) {
        self.extras = extras
        self.registry = registry
        self.shell = shell
        super.init()
        item.button?.image = NSImage(systemSymbolName: "rectangle.on.rectangle.angled", accessibilityDescription: "NotchDeck")
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
    }

    public func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        add("Open Deck", to: menu) { $0.shell.toggle() }
        menu.addItem(.separator())
        menu.addItem(.sectionHeader(title: "Cards"))
        for card in registry.cards {
            let id = card.id
            add(card.title, on: registry.phase(of: id).isOn, to: menu) { menu in
                if menu.registry.phase(of: id).isOn { menu.registry.turnOff(id) } else { menu.registry.turnOn(id) }
            }
        }
        menu.addItem(.separator())
        add("Settings…", key: ",", to: menu) { $0.shell.openSettings() }
        for extra in extras { add(extra.title, to: menu) { _ in extra.run() } }
        menu.addItem(.separator())
        add("Quit NotchDeck", key: "q", to: menu) { _ in NSApp.terminate(nil) }
    }

    private func add(_ title: String, on: Bool = false, key: String = "", to menu: NSMenu, _ run: @escaping (StatusMenu) -> Void) {
        let action = MenuAction { [weak self] in if let self { run(self) } }
        let item = NSMenuItem(title: title, action: #selector(MenuAction.fire), keyEquivalent: key)
        item.target = action
        // The item keeps its action alive.
        item.representedObject = action
        item.state = on ? .on : .off
        menu.addItem(item)
    }
}

private final class MenuAction: NSObject {
    private let run: () -> Void
    init(_ run: @escaping () -> Void) { self.run = run }
    @objc func fire() { run() }
}
