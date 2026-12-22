import Sparkle

/// Updates from the project's own feed, checked against its signing key. Sparkle asks once whether it
/// may look for updates by itself. Until then nothing goes over the network.
final class Updater {
    private let sparkle = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)

    var checksDaily: Bool { sparkle.updater.automaticallyChecksForUpdates }
    func setChecksDaily(_ on: Bool) -> Bool {
        sparkle.updater.automaticallyChecksForUpdates = on
        return on
    }
    func check() { sparkle.checkForUpdates(nil) }
}
