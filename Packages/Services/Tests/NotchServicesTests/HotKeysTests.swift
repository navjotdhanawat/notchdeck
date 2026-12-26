import Carbon.HIToolbox
import NotchCore
import Testing
@testable import NotchServices

@Suite(.serialized) struct HotKeysTests {
    // Nobody's shortcuts.
    private let free = CardShortcut(keyCode: UInt32(kVK_F19), key: "F19", modifiers: [.control, .option, .shift])

    @Test func registersAndLetsGo() {
        let keys = HotKeys()
        #expect(keys.register(free) {} == nil)
        keys.unregisterAll()
        #expect(keys.register(free) {} == nil)
        keys.unregisterAll()
    }

    @Test func saysWhenItIsHeldAlone() {
        // Stands in for another app that asked for the keys alone. Most apps do not, and those cannot be found.
        var other: EventHotKeyRef?
        RegisterEventHotKey(free.keyCode, UInt32(controlKey | optionKey | shiftKey), EventHotKeyID(signature: 1, id: 1), GetApplicationEventTarget(), OptionBits(kEventHotKeyExclusive), &other)
        let keys = HotKeys()
        #expect(keys.register(free) {} == .otherApp)
        keys.unregisterAll()
        if let other { UnregisterEventHotKey(other) }
        #expect(keys.register(free) {} == nil)
        keys.unregisterAll()
    }
}
