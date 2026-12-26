import AppKit
import Carbon.HIToolbox
import NotchCore
import NotchServices
import NotchShell

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var registry: CardRegistry?
    private var shell: DeckShell?
    private var menu: StatusMenu?
    private var settings: SettingsWindow?
    private let hotKeys = HotKeys()
    private var updater: Updater?
    private var shortcuts: Task<Void, Never>?

    func applicationDidFinishLaunching(_ notification: Notification) {
        if Checks.runIfAsked() { return }
        // A second copy would draw a second deck over the first.
        if let other = NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "")
            .first(where: { $0 != .current }) {
            Log.category("app").notice("Already running as \(other.processIdentifier). Quitting.")
            return NSApp.terminate(nil)
        }
        start(storage: URL.applicationSupportDirectory.appending(path: "NotchDeck"))
    }

    func applicationWillTerminate(_ notification: Notification) {
        registry?.stopCards()
        shell?.stop()
        shortcuts?.cancel()
        hotKeys.unregisterAll()
    }

    private func start(storage: URL) {
        let registry = CardRegistry(cards: CardCatalog.cards(storage: storage), storedIn: storage)
        let shell = DeckShell(registry: registry, showsOnExternalDisplays: ExternalDisplays.isOn)
        let updater = Updater()
        let commands = [AppCommand("Check for Updates…") { updater.check() }]
        let settings = SettingsWindow(registry: registry, switches: [
            SettingSwitch("Open at login", isOn: { LoginItem.isOn }, set: LoginItem.set),
            SettingSwitch("Show on external displays", isOn: { ExternalDisplays.isOn }) { [weak shell] on in
                shell?.showsOnExternalDisplays = on
                return ExternalDisplays.set(on)
            },
            SettingSwitch("Check for updates every day", isOn: { updater.checksDaily }, set: updater.setChecksDaily),
        ], commands: commands)
        shell.openSettings = { settings.show($0) }
        self.registry = registry
        self.shell = shell
        self.settings = settings
        self.updater = updater
        menu = StatusMenu(registry: registry, shell: shell, commands: commands)

        registry.startCards()
        shell.start()
        // An addon that is not installed takes no shortcut from other apps.
        let installed = Observations { Set(registry.installedCards.map(\.id)) }
        shortcuts = Task { [weak self] in
            var known: Set<CardID>?
            for await ids in installed where ids != known {
                known = ids
                self?.registerShortcuts()
            }
        }
    }

    private func registerShortcuts() {
        hotKeys.unregisterAll()
        register(UInt32(kVK_ANSI_D), "the deck") { [weak shell] in shell?.toggle() }
        for card in registry?.installedCards ?? [] {
            guard let shortcut = card.shortcut else { continue }
            let id = card.id
            register(shortcut.keyCode, card.title) { [weak shell] in shell?.toggle(id) }
        }
    }

    private func register(_ keyCode: UInt32, _ name: String, action: @escaping () -> Void) {
        if !hotKeys.register(keyCode: keyCode, action: action) {
            Log.category("app").error("Another app owns the shortcut for \(name, privacy: .public).")
        }
    }
}
