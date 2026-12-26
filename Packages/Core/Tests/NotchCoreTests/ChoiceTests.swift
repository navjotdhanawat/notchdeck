import Foundation
import Testing
@testable import NotchCore

struct ShortcutsTests {
    private let one = FakeCard("one"), two = FakeCard("two")
    private let v = CardShortcut(keyCode: 9, key: "V"), c = CardShortcut(keyCode: 8, key: "C", modifiers: [.control, .command])

    private func make(changed: [String: CardShortcut] = [:], save: @escaping ([String: CardShortcut]) -> Void = { _ in }) -> Shortcuts {
        one.shortcut = v
        return Shortcuts(registry: CardRegistry(cards: [one, two]), changed: changed, save: save)
    }

    @Test func writesKeysInApplesOrder() {
        #expect(v.label == "⌃⌥V")
        #expect(CardShortcut(keyCode: 9, key: "V", modifiers: [.command, .shift, .control]).symbols == ["⌃", "⇧", "⌘", "V"])
    }

    @Test func leavesOrdinaryShortcutsToOtherApps() {
        for held in [[], .command, .option, .control, [.command, .shift], [.option, .shift]] as [CardShortcut.Modifiers] {
            #expect(!CardShortcut(keyCode: 8, key: "C", modifiers: held).isAllowed)
        }
        #expect(v.isAllowed && c.isAllowed)
    }

    @Test func onlyTheDeckAndCardsWithAShortcutAreListenedFor() {
        let shortcuts = make()
        #expect(shortcuts.active.map(\.id) == [Shortcuts.deck, "one"])
        shortcuts.isRecording = true
        #expect(shortcuts.active.isEmpty)
    }

    @Test func aChangeIsKeptAndTheStandardOneIsNoChange() {
        var saved: [String: CardShortcut]?
        let shortcuts = make { saved = $0 }
        #expect(shortcuts.change("one", to: c) == nil)
        #expect(shortcuts.shortcut(of: "one") == c && shortcuts.isChanged("one") && saved == ["one": c])
        #expect(shortcuts.change("one", to: v) == nil)
        #expect(!shortcuts.isChanged("one") && saved == [:])
    }

    @Test func aShortcutHasOneOwner() {
        let shortcuts = make()
        #expect(shortcuts.change(Shortcuts.deck, to: v) == "Fake")
        #expect(shortcuts.change("one", to: CardShortcut(keyCode: 2, key: "d")) == "The deck")
        #expect(shortcuts.change("one", to: v) == nil, "its own is fine")
    }

    @Test func anAddonThatIsNotInstalledTakesNone() {
        let addon = FakeAddon("addon")
        addon.shortcut = v
        let shortcuts = Shortcuts(registry: CardRegistry(cards: [addon]))
        #expect(shortcuts.active.map(\.id) == [Shortcuts.deck])
        #expect(shortcuts.change(Shortcuts.deck, to: v) != nil, "but it is kept free for it")
    }

    @Test func filesAreReadAgain() {
        let folder = FileManager.default.temporaryDirectory.appending(path: "choices-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        one.shortcut = v
        let registry = CardRegistry(cards: [one])
        _ = Shortcuts(registry: registry, storedIn: folder).change("one", to: c)
        #expect(Shortcuts(registry: registry, storedIn: folder).shortcut(of: "one") == c)
        let look = NotchLook(storedIn: folder)
        look.choose(nil)
        look.showPet(false)
        let next = NotchLook(storedIn: folder)
        #expect(next.choice.effect == nil && !next.choice.showsPet)
    }
}

struct NotchLookTests {
    @Test func showsAChosenLightForAMoment() async {
        let look = NotchLook(shows: .milliseconds(30))
        #expect(look.light(for: nil) == nil)
        look.choose(.ripple)
        #expect(look.light(for: nil) == NotchLight(.ripple, .listening))
        await until { look.preview == nil }
        #expect(look.light(for: nil) == nil)
    }

    @Test func offMeansNoLightForAnyCard() {
        let look = NotchLook()
        #expect(look.light(for: .asking) == NotchLight(.aurora, .asking))
        look.choose(nil)
        #expect(look.light(for: .asking) == nil && look.light(for: nil) == nil)
    }
}
