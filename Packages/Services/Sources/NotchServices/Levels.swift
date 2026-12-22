import AppKit
import AudioToolbox
import CoreAudio

public nonisolated struct Volume: Equatable, Sendable {
    /// 0 to 1.
    public var level: Double
    public var isMuted: Bool
    /// The name of the speakers or headphones.
    public var device: String
    public init(level: Double, isMuted: Bool, device: String) {
        self.level = level
        self.isMuted = isMuted
        self.device = device
    }
}

/// The volume of whatever plays the Mac's sound.
@MainActor public protocol VolumeControlling: AnyObject {
    /// `nil` when the output has no volume of its own, like many HDMI displays.
    var volume: Volume? { get }
    func setLevel(_ level: Double)
    func setMuted(_ muted: Bool)
    /// Calls back on the main thread after every change, also when the output changes.
    func startWatching(_ changed: @escaping () -> Void)
    func stopWatching()
}

/// Brightness of the built-in display. macOS has no public way to read it.
@MainActor public protocol BrightnessControlling: AnyObject {
    /// 0 to 1, or `nil` when it cannot be read on this Mac.
    var level: Double? { get }
    func setLevel(_ level: Double)
    func startWatching(_ changed: @escaping () -> Void)
    func stopWatching()
}

/// Hops from the system's own threads to the main thread. Handed to C as a pointer.
private nonisolated final class Signal: Sendable {
    let fire: @MainActor @Sendable () -> Void
    init(_ fire: @escaping @MainActor @Sendable () -> Void) { self.fire = fire }
    func send() { Task { @MainActor in fire() } }
}

// MARK: - Volume

public final class SystemVolume: VolumeControlling {
    private var changed: (() -> Void)?
    private var signal: Signal?
    private var watched: AudioObjectID?

    public init() {}

    public var volume: Volume? {
        guard let device = Self.output, let level: Float32 = Self.read(device, Self.level, 0) else { return nil }
        let muted: UInt32 = Self.read(device, Self.mute, 0) ?? 0
        return Volume(level: Double(level), isMuted: muted != 0, device: Self.name(device))
    }

    public func setLevel(_ level: Double) {
        guard let device = Self.output else { return }
        Self.write(device, Self.level, Float32(min(max(level, 0), 1)))
    }

    public func setMuted(_ muted: Bool) {
        guard let device = Self.output else { return }
        Self.write(device, Self.mute, UInt32(muted ? 1 : 0))
    }

    public func startWatching(_ changed: @escaping () -> Void) {
        stopWatching()
        self.changed = changed
        let signal = Signal { [weak self] in self?.heard() }
        self.signal = signal
        listen(true, to: AudioObjectID(kAudioObjectSystemObject), Self.defaultOutput, signal)
        watch(Self.output, signal)
    }

    public func stopWatching() {
        guard let signal else { return }
        watch(nil, signal)
        listen(false, to: AudioObjectID(kAudioObjectSystemObject), Self.defaultOutput, signal)
        self.signal = nil
        changed = nil
        Self.retire(signal)
    }

    private func heard() {
        guard let signal else { return }
        if Self.output != watched { watch(Self.output, signal) }
        changed?()
    }

    private func watch(_ device: AudioObjectID?, _ signal: Signal) {
        for (on, target) in [(false, watched), (true, device)] {
            guard let target else { continue }
            listen(on, to: target, Self.level, signal)
            listen(on, to: target, Self.mute, signal)
        }
        watched = device
    }

    private func listen(_ on: Bool, to object: AudioObjectID, _ address: AudioObjectPropertyAddress, _ signal: Signal) {
        var address = address
        let context = Unmanaged.passUnretained(signal).toOpaque()
        if on { AudioObjectAddPropertyListener(object, &address, Self.listener, context) } else { AudioObjectRemovePropertyListener(object, &address, Self.listener, context) }
    }

    /// A callback may still be on its way when a listener is removed, so the object it points to
    /// is let go a little later.
    private static func retire(_ signal: Signal) {
        Task { try? await Task.sleep(for: .seconds(2)); withExtendedLifetime(signal) {} }
    }

    private nonisolated static let listener: AudioObjectPropertyListenerProc = { _, _, _, context in
        if let context { Unmanaged<Signal>.fromOpaque(context).takeUnretainedValue().send() }
        return noErr
    }

    // MARK: Core Audio

    private nonisolated static func address(_ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }
    private nonisolated static let level = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyScopeOutput)
    private nonisolated static let mute = address(kAudioDevicePropertyMute, kAudioDevicePropertyScopeOutput)
    private nonisolated static let defaultOutput = address(kAudioHardwarePropertyDefaultOutputDevice, kAudioObjectPropertyScopeGlobal)

    private static var output: AudioObjectID? {
        let device: AudioObjectID? = read(AudioObjectID(kAudioObjectSystemObject), defaultOutput, 0)
        return device == kAudioObjectUnknown ? nil : device
    }

    private static func name(_ device: AudioObjectID) -> String {
        var name = address(kAudioObjectPropertyName, kAudioObjectPropertyScopeGlobal)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(device, &name, 0, nil, &size, &value) == noErr, let value else { return "Speakers" }
        return value.takeRetainedValue() as String
    }

    private static func read<Value: BitwiseCopyable>(_ object: AudioObjectID, _ address: AudioObjectPropertyAddress, _ empty: Value) -> Value? {
        var address = address, value = empty, size = UInt32(MemoryLayout<Value>.size)
        guard AudioObjectHasProperty(object, &address), AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value) == noErr else { return nil }
        return value
    }

    private static func write<Value: BitwiseCopyable>(_ object: AudioObjectID, _ address: AudioObjectPropertyAddress, _ value: Value) {
        var address = address, value = value
        AudioObjectSetPropertyData(object, &address, 0, nil, UInt32(MemoryLayout<Value>.size), &value)
    }
}

// MARK: - Brightness

/// PRIVATE API. The DisplayServices calls are looked up at run time, so when a macOS update removes
/// them the level is `nil` and the card shows volume only. Listed in README.md.
public final class SystemBrightness: BrightnessControlling {
    private typealias CanChange = @convention(c) (CGDirectDisplayID) -> Bool
    private typealias Get = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias Set = @convention(c) (CGDirectDisplayID, Float) -> Int32
    private typealias Callback = @convention(c) (CFNotificationCenter?, UnsafeMutableRawPointer?, CFString?, UnsafeRawPointer?, CFDictionary?) -> Void
    private typealias Register = @convention(c) (CGDirectDisplayID, UnsafeMutableRawPointer?, Callback) -> Int32
    private typealias Unregister = @convention(c) (CGDirectDisplayID, UnsafeMutableRawPointer?) -> Int32

    private struct Calls {
        let canChange: CanChange, get: Get, set: Set, register: Register, unregister: Unregister

        init?(path: String) {
            guard let library = dlopen(path, RTLD_LAZY) else { return nil }
            func find<Function>(_ name: String, _ type: Function.Type) -> Function? {
                dlsym(library, "DisplayServices" + name).map { unsafeBitCast($0, to: type) }
            }
            guard let canChange = find("CanChangeBrightness", CanChange.self), let get = find("GetBrightness", Get.self),
                  let set = find("SetBrightness", Set.self),
                  let register = find("RegisterForBrightnessChangeNotifications", Register.self),
                  let unregister = find("UnregisterForBrightnessChangeNotifications", Unregister.self) else { return nil }
            self.canChange = canChange
            self.get = get
            self.set = set
            self.register = register
            self.unregister = unregister
        }
    }

    private let calls: Calls?
    private var signal: Signal?
    private var watched: CGDirectDisplayID?
    private var screens: (any NSObjectProtocol)?

    public init(framework: String = "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices") {
        calls = Calls(path: framework)
    }

    /// Gone while the lid is closed.
    private var display: CGDirectDisplayID? {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16), count: UInt32 = 0
        guard CGGetOnlineDisplayList(16, &ids, &count) == .success else { return nil }
        return ids.prefix(Int(count)).first { CGDisplayIsBuiltin($0) != 0 }
    }

    public var level: Double? {
        guard let calls, let display, calls.canChange(display) else { return nil }
        var value: Float = 0
        return calls.get(display, &value) == 0 ? Double(value) : nil
    }

    public func setLevel(_ level: Double) {
        guard let calls, let display else { return }
        _ = calls.set(display, Float(min(max(level, 0), 1)))
    }

    public func startWatching(_ changed: @escaping () -> Void) {
        stopWatching()
        guard calls != nil else { return }
        signal = Signal { [weak self] in if self?.signal != nil { changed() } }
        watch()
        screens = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.watch()
                self?.signal?.send()
            }
        }
    }

    public func stopWatching() {
        if let screens { NotificationCenter.default.removeObserver(screens) }
        screens = nil
        guard let signal else { return }
        if let watched { _ = calls?.unregister(watched, Unmanaged.passUnretained(signal).toOpaque()) }
        watched = nil
        self.signal = nil
        // See SystemVolume.retire.
        Task { try? await Task.sleep(for: .seconds(2)); withExtendedLifetime(signal) {} }
    }

    private func watch() {
        guard let calls, let signal, display != watched else { return }
        let context = Unmanaged.passUnretained(signal).toOpaque()
        if let watched { _ = calls.unregister(watched, context) }
        watched = display
        if let display { _ = calls.register(display, context, Self.callback) }
    }

    private nonisolated static let callback: Callback = { _, context, _, _, _ in
        if let context { Unmanaged<Signal>.fromOpaque(context).takeUnretainedValue().send() }
    }
}
