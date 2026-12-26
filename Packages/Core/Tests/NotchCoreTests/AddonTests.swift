import Testing
@testable import NotchCore

struct AddonTests {
    @Test func staysOutOfTheWayUntilInstalled() async {
        let addon = FakeAddon("addon")
        let registry = CardRegistry(cards: [FakeCard("a"), addon])
        registry.startCards()
        await until { registry.phase(of: "a") == .running }
        #expect(registry.phase(of: "addon") == .off)
        #expect(!registry.isUndecided("addon"), "or the deck would offer it")
        #expect(registry.installedCards.map(\.id) == ["a"])
        #expect(registry.addons.map(\.id) == ["addon"])
        #expect(addon.installs == 0 && addon.starts == 0)
    }

    @Test func turningOnInstallsThenStarts() async {
        let addon = FakeAddon("addon")
        addon.waits = true
        var saved = DeckSettings()
        let registry = CardRegistry(cards: [addon]) { saved = $0 }
        registry.turnOn("addon")
        await until { registry.phase(of: "addon") == .installing(InstallProgress(step: "Half", fraction: 0.5)) }
        #expect(registry.phase(of: "addon") == .installing(InstallProgress(step: "Half", fraction: 0.5)))
        #expect(addon.starts == 0)
        addon.waits = false
        await until { registry.phase(of: "addon") == .running }
        #expect(registry.phase(of: "addon") == .running)
        #expect(registry.isInstalled("addon"))
        // The next launch starts it without another download.
        let next = CardRegistry(cards: [addon], settings: saved)
        next.startCards()
        await until { next.phase(of: "addon") == .running }
        #expect(next.phase(of: "addon") == .running && addon.installs == 1)
    }

    @Test func cancelLeavesItUninstalled() async {
        let addon = FakeAddon("addon")
        addon.waits = true
        let registry = CardRegistry(cards: [addon])
        registry.turnOn("addon")
        await until { addon.installs == 1 }
        registry.turnOff("addon")
        #expect(registry.phase(of: "addon") == .off)
        try? await Task.sleep(for: .milliseconds(30))
        #expect(registry.phase(of: "addon") == .off, "a late report changes nothing")
        #expect(!registry.isInstalled("addon") && addon.starts == 0)
    }

    @Test func aFailedInstallCanBeTriedAgain() async {
        let addon = FakeAddon("addon")
        addon.error = Broken()
        let registry = CardRegistry(cards: [addon])
        registry.turnOn("addon")
        await until { registry.phase(of: "addon") == .failed("It broke.") }
        #expect(registry.phase(of: "addon") == .failed("It broke."))
        addon.error = nil
        registry.retry("addon")
        await until { registry.phase(of: "addon") == .running }
        #expect(registry.phase(of: "addon") == .running)
    }

    @Test func launchNeverDownloads() async {
        let addon = FakeAddon("addon")
        var settings = DeckSettings()
        settings.isOn["addon"] = true
        let registry = CardRegistry(cards: [addon], settings: settings)
        registry.startCards()
        #expect(registry.phase(of: "addon") == .failed("The download did not finish."))
        #expect(addon.installs == 0)
    }

    @Test func uninstallStopsItAndForgetsTheChoice() async {
        let addon = FakeAddon("addon")
        var saved = DeckSettings()
        let registry = CardRegistry(cards: [addon]) { saved = $0 }
        registry.turnOn("addon")
        await until { registry.phase(of: "addon") == .running }
        registry.uninstall("addon")
        await until { !addon.isInstalled }
        #expect(!registry.isInstalled("addon") && !addon.isInstalled)
        #expect(registry.phase(of: "addon") == .off && addon.stops >= 1)
        #expect(saved.isOn["addon"] == nil)
    }

    @Test func aFailedUninstallSaysSo() async {
        let addon = FakeAddon("addon")
        addon.isInstalled = true
        addon.keepsFiles = true
        let registry = CardRegistry(cards: [addon])
        registry.uninstall("addon")
        await until { registry.phase(of: "addon") != .off }
        #expect(registry.phase(of: "addon") == .failed("It broke."))
        #expect(registry.isInstalled("addon"))
    }

    @Test func orderCountsOnlyWhatTheOwnerSees() {
        let registry = CardRegistry(cards: [FakeAddon("addon"), FakeCard("a"), FakeCard("b"), FakeCard("c")])
        registry.move("c", to: 0)
        #expect(registry.installedCards.map(\.id) == ["c", "a", "b"])
        registry.move("c", to: 2)
        #expect(registry.installedCards.map(\.id) == ["a", "b", "c"])
        registry.move("a", to: 1)
        #expect(registry.installedCards.map(\.id) == ["b", "a", "c"])
    }
}
