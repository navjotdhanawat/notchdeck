import Carbon.HIToolbox
import Foundation
import NotchCore

/// Shortcuts that work in every app, without a permission.
public final class HotKeys {
    private var references: [EventHotKeyRef] = []
    private var handler: EventHandlerRef?
    private var actions: [UInt32: () -> Void] = [:]

    public init() {}

    /// Listens for it, and says who else does, as far as macOS tells. It is registered even then: whoever has it too may quit.
    @discardableResult
    public func register(_ shortcut: CardShortcut, action: @escaping () -> Void) -> ShortcutConflict? {
        installHandler()
        let flags = Self.flags(shortcut.modifiers)
        // macOS lets two apps register the same keys without a word. It refuses only when both ask for them alone,
        // so an app that did not ask that way, as most do not, cannot be found.
        let isFree = Self.isFree(shortcut.keyCode, flags)
        let id = UInt32(actions.count + 1)
        var reference: EventHotKeyRef?
        let status = RegisterEventHotKey(shortcut.keyCode, flags, EventHotKeyID(signature: 0x4E44_434B, id: id),
                                         GetApplicationEventTarget(), 0, &reference)
        guard status == noErr, let reference else { return .otherApp }
        references.append(reference)
        actions[id] = action
        if Self.macOSUses(shortcut.keyCode, flags) { return .macOS }
        return isFree ? nil : .otherApp
    }

    private static func flags(_ modifiers: CardShortcut.Modifiers) -> UInt32 {
        let all: [(CardShortcut.Modifiers, Int)] = [(.control, controlKey), (.option, optionKey), (.shift, shiftKey), (.command, cmdKey)]
        return UInt32(all.filter { modifiers.contains($0.0) }.reduce(0) { $0 | $1.1 })
    }

    private static func isFree(_ keyCode: UInt32, _ flags: UInt32) -> Bool {
        var reference: EventHotKeyRef?
        let status = RegisterEventHotKey(keyCode, flags, EventHotKeyID(signature: 0x4E44_434B, id: 0),
                                         GetApplicationEventTarget(), OptionBits(kEventHotKeyExclusive), &reference)
        if let reference { UnregisterEventHotKey(reference) }
        return status == noErr
    }

    /// The shortcuts that are turned on in System Settings > Keyboard.
    private static func macOSUses(_ keyCode: UInt32, _ flags: UInt32) -> Bool {
        var list: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&list) == noErr, let keys = list?.takeRetainedValue() as? [[String: Any]] else { return false }
        // Function and arrow keys are listed with fn, which nobody presses for them.
        let fn = 0x20000
        return keys.contains { key in
            guard key[kHISymbolicHotKeyEnabled as String] as? Bool == true, key[kHISymbolicHotKeyCode as String] as? Int == Int(keyCode),
                  let found = key[kHISymbolicHotKeyModifiers as String] as? Int else { return false }
            return found == Int(flags) || (keyCode >= 96 && found & ~fn == Int(flags))
        }
    }

    public func unregisterAll() {
        references.forEach { UnregisterEventHotKey($0) }
        references = []
        actions = [:]
        if let handler { RemoveEventHandler(handler) }
        handler = nil
    }

    private func installHandler() {
        guard handler == nil else { return }
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), hotKeyPressed, 1, &type, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }

    fileprivate func pressed(_ id: UInt32) { actions[id]?() }
}

/// Carbon calls this on the main thread.
private nonisolated func hotKeyPressed(_: EventHandlerCallRef?, event: EventRef?, context: UnsafeMutableRawPointer?) -> OSStatus {
    var id = EventHotKeyID()
    let status = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                                   MemoryLayout<EventHotKeyID>.size, nil, &id)
    guard status == noErr, let context else { return OSStatus(eventNotHandledErr) }
    let number = id.id
    let address = UInt(bitPattern: context)
    MainActor.assumeIsolated {
        Unmanaged<HotKeys>.fromOpaque(UnsafeRawPointer(bitPattern: address)!).takeUnretainedValue().pressed(number)
    }
    return noErr
}
