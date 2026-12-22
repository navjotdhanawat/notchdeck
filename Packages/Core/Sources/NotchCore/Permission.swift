import Foundation

public nonisolated enum PermissionStatus: Equatable, Sendable {
    case granted, denied, notDetermined
    /// It cannot be asked for yet, for example because the other app is not open.
    case unavailable
}

/// One macOS permission. `status` never shows a prompt; `request` may.
@MainActor public protocol Permission {
    /// As System Settings calls it, for example "Calendars".
    var name: String { get }
    /// What stops working without it, in one short sentence.
    var reason: String { get }
    var settingsURL: URL? { get }
    func status() async -> PermissionStatus
    func request() async -> PermissionStatus
}
