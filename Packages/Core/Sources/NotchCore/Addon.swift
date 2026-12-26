import Foundation

/// How far an install has come.
public nonisolated struct InstallProgress: Equatable, Sendable {
    /// What happens now, for example "Downloading speech".
    public let step: String
    /// 0 to 1, over all steps.
    public let fraction: Double
    public init(step: String, fraction: Double) {
        self.step = step
        self.fraction = min(max(fraction, 0), 1)
    }
}

/// A card that is not there until the owner installs it, because it needs a large download first.
///
/// Until then it is only in Settings, under Addons. The files on disk say whether it is installed.
@MainActor public protocol AddonCard: NotchCard {
    /// In bytes, shown before the owner installs it.
    var downloadSize: Int64 { get }
    var isInstalled: Bool { get }
    /// Runs again from the start after it was cancelled or failed. Leaves nothing behind when it throws.
    func install(_ report: @escaping @MainActor (InstallProgress) -> Void) async throws
    /// Removes only what `install` made. The card is stopped by then.
    func uninstall() throws
}
