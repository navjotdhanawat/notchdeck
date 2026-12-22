import Carbon.HIToolbox
import Testing
@testable import NotchServices

struct HotKeysTests {
    @Test func registersAndLetsGo() {
        let keys = HotKeys()
        // F19 with Control and Option: nobody's shortcut.
        #expect(keys.register(keyCode: UInt32(kVK_F19)) {})
        keys.unregisterAll()
        #expect(keys.register(keyCode: UInt32(kVK_F19)) {})
        keys.unregisterAll()
    }
}
