import OSLog

/// Local only. Read it in Console, or with `log show --predicate 'subsystem == "…"'`.
/// Never log what was copied, file names or event titles.
public nonisolated enum Log {
    public static let subsystem = "com.navjotdhanawat.NotchDeck"
    public static func category(_ name: String) -> Logger { Logger(subsystem: subsystem, category: name) }
}
