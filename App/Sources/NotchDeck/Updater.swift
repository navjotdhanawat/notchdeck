import AppKit
import Sparkle

/// Updates from the project's own feed, checked against its signing key. Sparkle asks once whether it
/// may look for updates by itself. Until then nothing goes over the network.
final class Updater: NSObject, SPUStandardUserDriverDelegate {
    private lazy var sparkle = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: self)

    override init() {
        super.init()
        _ = sparkle
    }

    var checksDaily: Bool { sparkle.updater.automaticallyChecksForUpdates }
    func setChecksDaily(_ on: Bool) -> Bool {
        sparkle.updater.automaticallyChecksForUpdates = on
        return on
    }
    var lastCheck: Date? { sparkle.updater.lastUpdateCheckDate }
    /// What the daily check does.
    func checkQuietly() { sparkle.updater.checkForUpdatesInBackground() }
    func check() {
        NSApp.activate()
        sparkle.checkForUpdates(nil)
    }

    // An app without a Dock icon is hardly ever the active one, and then its windows open below all others,
    // or on the desktop while the owner looks at a full screen. The offer goes above whatever is in front.
    // It takes the keyboard only when the owner asked for it.
    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        let wasAsked = state.userInitiated
        // Called just before the window opens.
        Task {
            if wasAsked { NSApp.activate() }
            for window in NSApp.windows where window.isVisible && Self.isSparkles(window) {
                // Where a window goes is decided when it is shown, so it is shown again.
                window.orderOut(nil)
                window.collectionBehavior.formUnion([.moveToActiveSpace, .fullScreenAuxiliary])
                window.orderFrontRegardless()
                if wasAsked { window.makeKey() }
            }
        }
    }

    private static func isSparkles(_ window: NSWindow) -> Bool {
        window.windowController.map { Bundle(for: type(of: $0)) == Bundle(for: SPUUpdater.self) } ?? false
    }
}
