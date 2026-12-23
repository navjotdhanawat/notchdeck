import AppKit

/// Chooses Check for Updates while another app is in front, as it is for anyone who uses the menu, and
/// sees whether the answer can be seen. Asks the real feed and installs nothing. Run it from a copy with an
/// older version number and a home folder of its own, once over an ordinary window and once over a full screen.
struct UpdateCheck {
    func run() async -> Bool {
        let report = Report(), updater = Updater()
        // An app that has just started may still come forward. Time for another one to take over, as in real use.
        await pause(7000)
        report.context = { "in front: \(NSWorkspace.shared.frontmostApplication?.localizedName ?? "nothing"), windows \(Self.windows())" }
        print("OVER", NSWorkspace.shared.frontmostApplication?.localizedName ?? "nothing", Self.windows().count, "windows")
        report.check("another app is in front", !NSApp.isActive)
        if CommandLine.arguments.contains("quietly") { updater.checkQuietly() } else { updater.check() }
        report.check("an update is offered", await until(15) { NSApp.windows.contains { $0.isVisible && $0.styleMask.contains(.titled) && $0.frame.width > 450 } })
        await pause(800)
        report.check("the offer is above the windows of other apps", Self.windows().first == getpid())
        return report.passed
    }

    /// Who owns the ordinary windows on the screen, from front to back.
    private static func windows() -> [pid_t] {
        let all = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        return all.filter { $0[kCGWindowLayer as String] as? Int == 0 }.compactMap { $0[kCGWindowOwnerPID as String] as? pid_t }
    }
}
