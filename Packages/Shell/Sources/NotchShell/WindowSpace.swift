import AppKit

/// Keeps windows in place while macOS moves everything else: in Mission Control, on the way to another
/// space or a full-screen app, and with Show Desktop.
public protocol WindowSpace {
    /// Returns whether the window is held in place.
    @discardableResult func hold(_ window: NSWindow) -> Bool
}

/// One more space that lies over all others and is always shown. macOS has no public way.
///
/// A window that joins all spaces is drawn once at the top of Mission Control and again in the picture of each
/// desktop, and it slides away with a space that is left. Without these calls that is what it does.
public final class SystemWindowSpace: WindowSpace {
    private nonisolated struct Calls {
        typealias Connection = @convention(c) () -> Int32
        typealias Create = @convention(c) (Int32, Int32, CFDictionary?) -> UInt64
        typealias SetLevel = @convention(c) (Int32, UInt64, Int32) -> Int32
        typealias Show = @convention(c) (Int32, CFArray) -> Int32
        typealias Add = @convention(c) (Int32, CFArray, CFArray) -> Int32
        typealias Destroy = @convention(c) (Int32, UInt64) -> Int32
        let connection: Connection, create: Create, setLevel: SetLevel, show: Show, add: Add, destroy: Destroy

        init?(path: String) {
            guard let library = dlopen(path, RTLD_LAZY) else { return nil }
            func find<Function>(_ name: String, _ type: Function.Type) -> Function? {
                dlsym(library, "SLS" + name).map { unsafeBitCast($0, to: type) }
            }
            guard let connection = find("MainConnectionID", Connection.self), let create = find("SpaceCreate", Create.self),
                  let setLevel = find("SpaceSetAbsoluteLevel", SetLevel.self), let show = find("ShowSpaces", Show.self),
                  let add = find("AddWindowsToSpaces", Add.self), let destroy = find("SpaceDestroy", Destroy.self) else { return nil }
            self.connection = connection
            self.create = create
            self.setLevel = setLevel
            self.show = show
            self.add = add
            self.destroy = destroy
        }
    }

    private let calls: Calls?
    /// Made for the first window.
    private var space: UInt64?

    public init(framework: String = "/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight") {
        calls = Calls(path: framework)
    }

    isolated deinit {
        if let calls, let space { _ = calls.destroy(calls.connection(), space) }
    }

    @discardableResult public func hold(_ window: NSWindow) -> Bool {
        guard let calls, window.windowNumber > 0, let space = space ?? make(calls) else { return false }
        _ = calls.add(calls.connection(), [window.windowNumber] as CFArray, [space] as CFArray)
        return true
    }

    private func make(_ calls: Calls) -> UInt64? {
        let made = calls.create(calls.connection(), 1, nil)
        guard made != 0 else { return nil }
        // The level of ordinary spaces. Any higher, and the deck would cover its own menus.
        _ = calls.setLevel(calls.connection(), made, 0)
        _ = calls.show(calls.connection(), [made] as CFArray)
        space = made
        return made
    }
}
