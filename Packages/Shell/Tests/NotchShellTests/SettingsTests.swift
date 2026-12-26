import NotchCore
import Testing
@testable import NotchShell

struct SettingsTests {
    private func model(_ registry: CardRegistry) -> SettingsModel {
        SettingsModel(registry: registry, shortcuts: Shortcuts(registry: registry), look: NotchLook(), general: [], notch: [], updates: nil)
    }

    @Test func theSidebarSaysWhatNeedsTheOwner() async {
        let addon = StubAddon()
        let model = model(await running([StubCard("on"), StubCard("off"), StubCard("denied", asks: true), addon], off: ["off"]))
        #expect(model.status(of: "on") == .none && model.status(of: "off") == .off && model.status(of: "addon") == .size(1))
        model.registry.turnOn("denied")
        for _ in 0..<200 where model.status(of: "denied") == .none { try? await Task.sleep(for: .milliseconds(5)) }
        #expect(model.status(of: "denied") == .problem("Needs access to Test"))
        #expect(model.cards.map(\.id) == ["on", "off", "denied"], "addons have a part of their own")
    }

    @Test func lightAndPetAreOfferedOnceAnAddonIsInstalled() async {
        let addon = StubAddon(), registry = await running([StubCard("a"), addon])
        #expect(!model(registry).usesLook)
        registry.turnOn("addon")
        for _ in 0..<200 where !registry.isInstalled("addon") { try? await Task.sleep(for: .milliseconds(5)) }
        #expect(model(registry).usesLook)
    }

    @Test func aConflictIsExplained() async {
        let model = model(await running([]))
        #expect(model.conflict(of: Shortcuts.deck) == nil)
        model.shortcuts.conflicts = [Shortcuts.deck: .macOS]
        #expect(model.conflict(of: Shortcuts.deck)?.hasPrefix("macOS uses ⌃⌥D") == true)
    }
}
