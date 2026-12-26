import SwiftUI
@testable import NotchCore

struct Broken: LocalizedError { var errorDescription: String? { "It broke." } }

@Observable final class FakeCard: NotchCard {
    let id: CardID
    let title = "Fake"
    let summary = "A fake."
    let icon = "star"
    let accent = Color.red
    var requiredPermissions: [any Permission] = []
    var live: LiveInfo?
    var shortcut: CardShortcut?
    var error: (any Error)?
    var gate: AsyncStream<Void>?
    var starts = 0
    var stops = 0

    init(_ id: CardID) { self.id = id }

    func start() async throws {
        if let gate { for await _ in gate { break } }
        starts += 1
        if let error { throw error }
    }
    func stop() { stops += 1 }
    func expanded(_ placement: CardPlacement) -> some View { Text(title) }
}

final class FakePermission: Permission {
    let name = "Calendars", reason = "Needed to test."
    let settingsURL: URL? = nil
    var current: PermissionStatus
    var answer: PermissionStatus
    var requests = 0
    init(_ current: PermissionStatus, answer: PermissionStatus = .granted) { self.current = current; self.answer = answer }
    func status() async -> PermissionStatus { current }
    func request() async -> PermissionStatus { requests += 1; current = answer; return answer }
}

/// Waits for work on the main actor, up to a second.
func until(_ condition: () -> Bool) async {
    for _ in 0..<200 where !condition() { try? await Task.sleep(for: .milliseconds(5)) }
}

@Observable final class FakeAddon: AddonCard {
    let id: CardID
    let title = "Addon", summary = "An addon.", icon = "star"
    let accent = Color.red
    let downloadSize: Int64 = 1_000
    var isInstalled = false
    var shortcut: CardShortcut?
    var installs = 0
    var starts = 0
    var stops = 0
    var error: (any Error)?
    var keepsFiles = false
    /// Holds the install until it is finished or cancelled.
    var waits = false

    init(_ id: CardID) { self.id = id }
    func install(_ report: @escaping @MainActor (InstallProgress) -> Void) async throws {
        installs += 1
        report(InstallProgress(step: "Half", fraction: 0.5))
        while waits { try await Task.sleep(for: .milliseconds(5)) }
        if let error { throw error }
        isInstalled = true
    }
    func uninstall() throws {
        if keepsFiles { throw Broken() }
        isInstalled = false
    }
    func start() async throws { starts += 1 }
    func stop() { stops += 1 }
    func expanded(_ placement: CardPlacement) -> some View { Text(title) }
}
