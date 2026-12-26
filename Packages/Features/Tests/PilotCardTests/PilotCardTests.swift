import Foundation
import NotchCore
import NotchServices
import Testing
@testable import PilotCard

private func until(_ condition: () -> Bool) async {
    for _ in 0..<400 where !condition() { try? await Task.sleep(for: .milliseconds(5)) }
}

struct PilotCardTests {
    let folder = FileManager.default.temporaryDirectory.appending(path: "pilot-\(UUID().uuidString)")

    private func make(seconds: Double = 0.05) -> PilotCard {
        PilotCard(storage: folder, models: SimulatedModels(folder: folder.appending(path: "Pilot"), seconds: seconds),
                  pilot: SimulatedPilot(pace: 0.01), shows: .milliseconds(150))
    }
    private func names() -> [String] { ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).sorted() }

    @Test func installWritesItsFilesAndUninstallRemovesOnlyThose() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let card = make()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("mine".utf8).write(to: folder.appending(path: "other.txt"))
        var seen: [Double] = []
        #expect(!card.isInstalled)
        try await card.install { seen.append($0.fraction) }
        #expect(card.isInstalled && seen == seen.sorted() && seen.count > 10)
        #expect(names() == ["Pilot", "other.txt"])
        try card.uninstall()
        #expect(!card.isInstalled && names() == ["other.txt"])
    }

    @Test func aCancelledInstallLeavesNothing() async {
        defer { try? FileManager.default.removeItem(at: folder) }
        let card = make(seconds: 5)
        let install = Task { try await card.install { _ in } }
        await until { !names().isEmpty }
        #expect(names() == ["Pilot.partial"])
        install.cancel()
        _ = await install.result
        #expect(!card.isInstalled && names().isEmpty)
    }

    @Test func asksBeforeItAddsToTheCart() async {
        let card = make()
        #expect(card.shortcutPressed())
        #expect(card.stage == .listening && card.light == NotchLight(.aurora, .listening))
        await until { if case .asking = card.stage { true } else { false } }
        guard case .asking = card.stage else { Issue.record("it never asked"); return }
        #expect(card.steps.count == 3 && !card.steps.contains("Add it to the cart"))
        #expect(card.light?.mood == .asking && card.live?.opensPage == true && card.live?.style == .below)
        await until { card.live?.style == .beside }
        #expect(card.live?.style == .beside, "the row leaves, the question stays")
        card.answer(true)
        await until { card.stage == .finished("Done.") }
        #expect(card.stage == .finished("Done.") && card.steps.last == "Add it to the cart")
        #expect(card.light?.mood == .done)
        await until { card.light == nil }
        #expect(card.light == nil && card.live == nil, "nothing glows once it is over")
    }

    @Test func aNoEndsItWithoutTheStep() async {
        let card = make()
        card.begin(card.examples[0])
        await until { if case .asking = card.stage { true } else { false } }
        card.answer(false)
        await until { if case .finished = card.stage { true } else { false } }
        #expect(card.stage == .finished("Stopped there, as you said.") && card.steps.count == 3)
    }

    @Test func theShortcutAndTurningOffStopEverything() async {
        for stop in [{ (card: PilotCard) in _ = card.shortcutPressed() }, { $0.stop() }] {
            let card = make()
            card.begin(nil)
            await until { card.stage == .working }
            stop(card)
            #expect(card.stage == .idle && card.light == nil && card.live == nil)
            try? await Task.sleep(for: .milliseconds(60))
            #expect(card.stage == .idle && card.steps.isEmpty, "a late step changes nothing")
        }
    }

    @Test func theChosenLightIsShownAndKept() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let card = make()
        try await card.start()
        card.choose(.ripple)
        #expect(card.light == NotchLight(.ripple, .listening))
        await until { card.light == nil }
        #expect(card.light == nil)
        card.choose(nil)
        card.begin(nil)
        #expect(card.light == nil && card.live != nil, "without light the notch still says it")
        card.stop()
        let next = make()
        try await next.start()
        #expect(next.settingsData.effect == nil)
    }

    @Test func settingsFromBeforeThePetKeepTheirLight() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(#"{"version":1,"payload":{"effect":"trace"}}"#.utf8).write(to: folder.appending(path: "pilot.json"))
        let card = make()
        try await card.start()
        #expect(card.settingsData == PilotSettings(effect: .trace, showsPet: true))
    }

    @Test func thePetIsOutOnlyWhileThereIsARequest() async {
        let card = make()
        #expect(card.pet == nil)
        card.begin(nil)
        #expect(card.pet == .listen)
        await until { card.stage == .working }
        #expect(card.pet == .peek)
        card.showPet(false)
        #expect(card.pet == nil && card.light != nil)
        card.stop()
        try? FileManager.default.removeItem(at: folder)
    }

    @Test func thePetRestsWhileNothingChanges() async {
        let card = make()
        card.begin(card.examples[0])
        await until { if case .asking = card.stage { true } else { false } }
        #expect(card.pet == .listen)
        await until { card.pet == nil }
        #expect(card.pet == nil && card.light?.mood == .asking && card.live != nil, "the question itself stays")
        card.answer(true)
        #expect(card.pet == .peek, "the next change brings it back")
        await until { card.pet == .cheer }
        #expect(card.pet == .cheer)
        await until { card.pet == nil }
        #expect(card.pet == nil)
    }

    @Test func thePetNodsAtANo() async {
        let card = make()
        card.begin(card.examples[0])
        await until { if case .asking = card.stage { true } else { false } }
        card.answer(false)
        #expect(card.pet == .nod)
        await until { if case .finished = card.stage { true } else { false } }
        #expect(card.pet == .nod)
        card.begin(nil)
        #expect(card.pet == .listen && !card.declined)
        card.stop()
    }
}
