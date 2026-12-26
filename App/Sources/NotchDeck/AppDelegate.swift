import AppKit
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
    private var shortcuts: Shortcuts?
    private var registering: Task<Void, Never>?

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
        registering?.cancel()
        hotKeys.unregisterAll()
    }

    private func start(storage: URL) {
        let registry = CardRegistry(cards: CardCatalog.cards(storage: storage), storedIn: storage)
        let look = NotchLook(storedIn: storage), shortcuts = Shortcuts(registry: registry, storedIn: storage)
        let shell = DeckShell(registry: registry, look: look, showsOnExternalDisplays: ExternalDisplays.isOn)
        let updater = Updater()
        let checkForUpdates = AppCommand("Check for Updates…") { updater.check() }
        let settings = SettingsWindow(
            registry: registry, shortcuts: shortcuts, look: look,
            general: [SettingSwitch("Open at login", isOn: { LoginItem.isOn }, set: LoginItem.set)],
            notch: [SettingSwitch("Show on external displays", detail: "Each display gets its own deck", isOn: { ExternalDisplays.isOn }) { [weak shell] on in
                shell?.showsOnExternalDisplays = on
                return ExternalDisplays.set(on)
            }],
            updates: UpdateSettings(
                version: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "", lastCheck: { updater.lastCheck },
                daily: SettingSwitch("Check for updates every day", isOn: { updater.checksDaily }, set: updater.setChecksDaily), check: checkForUpdates))
        shell.openSettings = { settings.show($0) }
        self.registry = registry
        self.shell = shell
        self.settings = settings
        self.updater = updater
        self.shortcuts = shortcuts
        menu = StatusMenu(registry: registry, shell: shell, commands: [checkForUpdates])

        registry.startCards()
        shell.start()
        let wanted = Observations { (shortcuts.active, shortcuts.isRecording, shortcuts.checks) }
        registering = Task { [weak self] in
            for await (active, isRecording, _) in wanted { self?.register(active, isRecording: isRecording) }
        }
    }

    private func register(_ active: [Shortcuts.Active], isRecording: Bool) {
        hotKeys.unregisterAll()
        // While new keys are pressed the old answers stand.
        guard !isRecording else { return }
        var conflicts: [CardID: ShortcutConflict] = [:]
        for item in active {
            conflicts[item.id] = hotKeys.register(item.shortcut) { [weak shell] in
                if item.id == Shortcuts.deck { shell?.toggle() } else { shell?.toggle(item.id) }
            }
        }
        shortcuts?.conflicts = conflicts
    }
}
