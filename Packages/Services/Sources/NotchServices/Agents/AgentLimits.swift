import Foundation

/// How much of a subscription one time window has used up.
public nonisolated struct AgentLimit: Equatable, Sendable {
    public let minutes: Int
    /// In percent. Can go over 100.
    public let used: Double
    public let resets: Date?
    public init(minutes: Int, used: Double, resets: Date?) {
        self.minutes = minutes
        self.used = used
        self.resets = resets
    }
    /// Rounded down, so it never promises more than there is.
    public var left: Int { Int(max(0, 100 - used)) }
}

/// Finds the limits in what agents write down themselves. Nobody's server is asked, and no login is read.
nonisolated enum LimitFormat {
    /// What Claude Code gives its status line: code.claude.com/docs/en/statusline
    static func claude(_ payload: Data) -> [AgentLimit] {
        let root = (try? JSONSerialization.jsonObject(with: payload)) as? [String: Any]
        let limits = root?["rate_limits"] as? [String: Any]
        return [("five_hour", 300), ("seven_day", 10_080)].compactMap { name, minutes in
            limit(limits?[name], used: "used_percentage", minutes: minutes)
        }
    }

    /// The newest limits in the end of a Codex session file. `nil` when there are none in it.
    static func codex(_ end: Data) -> [AgentLimit]? {
        for line in end.split(separator: UInt8(ascii: "\n")).reversed() where line.range(of: Data(#""rate_limits""#.utf8)) != nil {
            guard let root = (try? JSONSerialization.jsonObject(with: Data(line))) as? [String: Any],
                  let body = root["payload"] as? [String: Any], body["type"] as? String == "token_count",
                  let limits = body["rate_limits"] as? [String: Any],
                  // Some models have a limit of their own beside the plan's.
                  (limits["limit_id"] as? String ?? "codex") == "codex" else { continue }
            let found = ["primary", "secondary"].compactMap { name -> AgentLimit? in
                guard let window = limits[name] as? [String: Any], let minutes = window["window_minutes"] as? Int else { return nil }
                return limit(window, used: "used_percent", minutes: minutes)
            }
            if !found.isEmpty { return found }
        }
        return nil
    }

    private static func limit(_ window: Any?, used: String, minutes: Int) -> AgentLimit? {
        guard minutes > 0, let window = window as? [String: Any], let share = (window[used] as? NSNumber)?.doubleValue, share.isFinite else { return nil }
        return AgentLimit(minutes: minutes, used: share, resets: (window["resets_at"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue) })
    }

    /// The session file a Codex hook names, when this event may have changed the limits.
    static func codexFile(_ payload: Data) -> URL? {
        guard let body = (try? JSONSerialization.jsonObject(with: payload)) as? [String: Any],
              ["Stop", "UserPromptSubmit"].contains(body["hook_event_name"] as? String),
              let path = body["transcript_path"] as? String, path.hasPrefix("/"), path.hasSuffix(".jsonl") else { return nil }
        return URL(filePath: path)
    }

    /// Session files grow to many megabytes, and only the newest entry counts.
    static func end(of file: URL, bytes: UInt64 = 512 << 10) -> Data? {
        guard let handle = try? FileHandle(forReadingFrom: file) else { return nil }
        defer { try? handle.close() }
        guard let size = try? handle.seekToEnd(), (try? handle.seek(toOffset: size > bytes ? size - bytes : 0)) != nil else { return nil }
        return try? handle.readToEnd()
    }
}
