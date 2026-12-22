import Carbon.HIToolbox
import Foundation
import NotchCore

/// Shortcuts that work in every app, without a permission. All use Control and Option.
public final class HotKeys {
    private var references: [EventHotKeyRef] = []
    private var handler: EventHandlerRef?
    private var actions: [UInt32: () -> Void] = [:]

    public init() {}

    /// Returns false when another app already owns the combination.
    @discardableResult
    public func register(keyCode: UInt32, action: @escaping () -> Void) -> Bool {
        installHandler()
        let id = UInt32(actions.count + 1)
        var reference: EventHotKeyRef?
        let status = RegisterEventHotKey(keyCode, UInt32(controlKey | optionKey), EventHotKeyID(signature: 0x4E44_434B, id: id),
                                         GetApplicationEventTarget(), 0, &reference)
        guard status == noErr, let reference else { return false }
        references.append(reference)
        actions[id] = action
        return true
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
