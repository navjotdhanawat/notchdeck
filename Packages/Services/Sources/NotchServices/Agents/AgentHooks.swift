import Foundation

public nonisolated enum AgentConnection: Equatable, Sendable {
    /// The agent is not on this Mac.
    case notInstalled
    case notConnected
    case connected
    /// Everything but how much of the subscription is left.
    case connectedWithoutLimits
    /// Connected by another version, or from another place on disk.
    case outdated
    /// Its hooks start a copy of NotchDeck that was moved or deleted, so nothing arrives.
    case lost
    /// The settings file cannot be used, and why.
    case blocked(String)
}

/// A change to an agent's settings file, worked out but not made. The owner sees `lines` first.
public nonisolated struct HookChange: Equatable, Sendable {
    public let agent: AgentKind
    public let file: URL
    public let isConnecting: Bool
    /// Hooks of the first NotchDeck are taken out too. They point at a program that is gone.
    public let removesOldNotchDeck: Bool
    /// What is added and removed. Everything else in the file stays.
    public let lines: [DetailLine]
    let before: Data?
    let after: Data
}

@MainActor public protocol AgentConnecting: Sendable {
    func connection(to agent: AgentKind) async -> AgentConnection
    /// - Parameter limits: whether Claude Code should also report how much of the subscription is left, which
    ///   takes its status line. `nil` adds that only where there is no status line, and otherwise changes nothing about it.
    func change(for agent: AgentKind, connecting: Bool, limits: Bool?) async throws -> HookChange
    /// Makes exactly the change that was shown, or none.
    func apply(_ change: HookChange) async throws
}

public nonisolated struct SystemAgentHooks: AgentConnecting, Sendable {
    public enum Failure: LocalizedError {
        case changedMeanwhile, notInApplications, unexpected
        public var errorDescription: String? {
            switch self {
            case .changedMeanwhile: "The file changed in the meantime. Look at the change again."
            case .notInApplications: "Move NotchDeck to the Applications folder first."
            case .unexpected: "The file has hooks or a status line in a form NotchDeck does not know."
            }
        }
    }

    let home: URL
    let helper: String
    let backups: URL
    /// Asks Claude Code for its version, for one event that older versions do not know.
    var claudeVersion: @Sendable () async -> [Int]? = { await Self.installedClaude() }

    /// - Parameters:
    ///   - helper: the `notchdeck-hook` program inside the app.
    ///   - backups: each file is copied here before it is changed.
    public init(home: URL = FileManager.default.homeDirectoryForCurrentUser, helper: URL, backups: URL) {
        self.home = home
        self.helper = helper.path
        self.backups = backups
    }

    // MARK: Reading

    @concurrent public func connection(to agent: AgentKind) async -> AgentConnection {
        guard FileManager.default.fileExists(atPath: folder(agent).path) else { return .notInstalled }
        do {
            guard let data = try read(agent) else { return .notConnected }
            let root = try JSONText(data)
            if agent == .claude, root["disableAllHooks"] == .literal("true") {
                return .blocked("Hooks are turned off by “disableAllHooks” in Claude Code’s settings.")
            }
            let found = Self.entries(root).filter { Self.isOurs($0.command) }
            if found.isEmpty { return .notConnected }
            let wanted = events(agent).map { "\($0.name) \(command(agent, asks: $0.asks))" }
            // Interrupt depends on the version, so it does not count either way.
            guard Set(found.map { "\($0.event) \($0.command)" }.filter { !$0.hasPrefix("Interrupt ") }) == Set(wanted) else {
                return found.contains { Self.startsNothing($0.command) } ? .lost : .outdated
            }
            return agent == .claude && !StatusLine.isOurs(root["statusLine"]) ? .connectedWithoutLimits : .connected
        } catch {
            return .blocked("\(file(agent).lastPathComponent) is not valid JSON, so NotchDeck leaves it alone.")
        }
    }

    @concurrent public func change(for agent: AgentKind, connecting: Bool, limits: Bool?) async throws -> HookChange {
        if connecting, helper.contains("/AppTranslocation/") || helper.hasPrefix("/Volumes/") { throw Failure.notInApplications }
        let before = try read(agent)
        var root = try before.map { try JSONText($0) } ?? .object([])
        guard case .object = root else { throw Failure.unexpected }
        var hooks = root["hooks"] ?? .object([])
        guard case .object(let members) = hooks else { throw Failure.unexpected }
        let hadOld = Self.entries(root).contains { Self.isOld($0.command) }
        for member in members { hooks[member.key] = Self.without(member.value) }
        if connecting {
            var events = events(agent)
            if agent == .claude, let version = await claudeVersion(), !version.lexicographicallyPrecedes([2, 1, 335]) {
                events.append(("Interrupt", false))
            }
            for event in events {
                var groups: [JSONText] = []
                if case .array(let existing)? = hooks[event.name] { groups = existing } else if hooks[event.name] != nil { throw Failure.unexpected }
                hooks[event.name] = .array(groups + [.object([.init(key: "hooks", value: .array([entry(agent, asks: event.asks)]))])])
            }
        }
        root["hooks"] = hooks == .object([]) ? nil : hooks
        if agent == .claude {
            let had = StatusLine.isOurs(root["statusLine"])
            if had { root["statusLine"] = StatusLine.without(root["statusLine"]) }
            if connecting, limits ?? (had || root["statusLine"] == nil) {
                guard let line = StatusLine.with(root["statusLine"], helper: quotedHelper) else { throw Failure.unexpected }
                root["statusLine"] = line
            }
        }
        let old = before.map { String(decoding: $0, as: UTF8.self) } ?? ""
        let text = root.written(indent: Self.indent(of: old)) + (before == nil || old.hasSuffix("\n") ? "\n" : "")
        return HookChange(agent: agent, file: file(agent), isConnecting: connecting, removesOldNotchDeck: hadOld,
                          lines: Self.difference(old, text), before: before, after: Data(text.utf8))
    }

    @concurrent public func apply(_ change: HookChange) async throws {
        guard try read(change.agent) == change.before else { throw Failure.changedMeanwhile }
        guard change.before != change.after else { return }
        _ = try JSONText(change.after)
        let files = FileManager.default
        // Settings are sometimes a link into a folder of dotfiles. The link stays.
        let target = change.file.resolvingSymlinksInPath()
        let mode = (try? files.attributesOfItem(atPath: target.path)[.posixPermissions]) as? Int ?? 0o600
        if let before = change.before {
            try files.createDirectory(at: backups, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            let stamp = Date.now.formatted(.verbatim("\(year: .defaultDigits)-\(month: .twoDigits)-\(day: .twoDigits) \(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)).\(minute: .twoDigits).\(second: .twoDigits)", timeZone: .current, calendar: .current))
            let copy = backups.appending(path: "\(change.agent.rawValue) \(stamp) \(UUID().uuidString.prefix(4)).json")
            try before.write(to: copy, options: .withoutOverwriting)
            try files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: copy.path)
        }
        try change.after.write(to: target, options: .atomic)
        try files.setAttributes([.posixPermissions: mode], ofItemAtPath: target.path)
    }

    // MARK: What is written

    private func folder(_ agent: AgentKind) -> URL { home.appending(path: agent == .claude ? ".claude" : ".codex") }
    private func file(_ agent: AgentKind) -> URL { folder(agent).appending(path: agent == .claude ? "settings.json" : "hooks.json") }
    private func read(_ agent: AgentKind) throws -> Data? {
        let file = file(agent)
        guard FileManager.default.fileExists(atPath: file.path) else { return nil }
        let data = try Data(contentsOf: file)
        return data.isEmpty ? nil : data
    }

    private func events(_ agent: AgentKind) -> [(name: String, asks: Bool)] {
        let both = ["SessionStart", "UserPromptSubmit", "PreToolUse", "PostToolUse", "Stop", "SessionEnd"]
        return (both + (agent == .claude ? ["PostToolUseFailure", "Notification", "StopFailure"] : [])).map { ($0, false) } + [("PermissionRequest", true)]
    }

    private var quotedHelper: String { "'" + helper.replacing("'", with: "'\\''") + "'" }

    /// Does nothing, and says nothing, once the app was deleted.
    private func command(_ agent: AgentKind, asks: Bool) -> String {
        let path = quotedHelper
        return "[ ! -x \(path) ] || \(path) \(agent.rawValue)" + (asks ? " ask" : "")
    }

    private func entry(_ agent: AgentKind, asks: Bool) -> JSONText {
        var members: [JSONText.Member] = [.init(key: "type", value: .string("command")), .init(key: "command", value: .string(command(agent, asks: asks)))]
        if asks {
            // Claude Code asks in its window at the same time. Codex waits for the hook first, so it gets the question back soon.
            members.append(.init(key: "timeout", value: .literal(agent == .claude ? "3600" : "45")))
        } else if agent == .claude {
            members.append(.init(key: "async", value: .literal("true")))
        } else {
            // Codex skips async hooks. The hook only hands the event over, so waiting for it costs milliseconds.
            // It allows no more than 3 seconds at the end of a session.
            members.append(.init(key: "timeout", value: .literal("3")))
        }
        return .object(members)
    }

    // MARK: Finding hooks

    static func isOurs(_ command: String) -> Bool { command.contains("/notchdeck-hook'") }
    /// Whether the program one of our hooks starts is gone. The hook itself says nothing about it.
    static func startsNothing(_ command: String) -> Bool {
        guard let path = command.firstMatch(of: #/^\[ ! -x '(.+?)' \] \|\| /#)?.1 else { return false }
        return !FileManager.default.isExecutableFile(atPath: String(path).replacing("'\\''", with: "'"))
    }
    static func isOld(_ command: String) -> Bool { command.contains("/notch-bridge\"") }

    private static func entries(_ root: JSONText) -> [(event: String, command: String)] {
        guard case .object(let events)? = root["hooks"] else { return [] }
        return events.flatMap { event -> [(String, String)] in
            guard case .array(let groups) = event.value else { return [] }
            return groups.flatMap { group -> [(String, String)] in
                guard case .array(let hooks)? = group["hooks"] else { return [] }
                return hooks.compactMap { hook in hook["command"]?.text.map { (event.key, $0) } }
            }
        }
    }

    /// The groups of one event without ours and the old app's. Groups and events that become empty go too.
    private static func without(_ groups: JSONText) -> JSONText? {
        guard case .array(let all) = groups else { return groups }
        let kept = all.compactMap { group -> JSONText? in
            guard case .array(let hooks)? = group["hooks"] else { return group }
            let others = hooks.filter { hook in !(hook["command"]?.text.map { isOurs($0) || isOld($0) } ?? false) }
            if others.count == hooks.count { return group }
            guard !others.isEmpty else { return nil }
            var group = group
            group["hooks"] = .array(others)
            return group
        }
        return kept.isEmpty && !all.isEmpty ? nil : .array(kept)
    }

    private static func indent(of text: String) -> String {
        text.firstMatch(of: /\n([ \t]+)"/).map { String($0.1) } ?? "  "
    }

    /// Changed lines in the order of the new file, each removed line where it used to be.
    static func difference(_ old: String, _ new: String) -> [DetailLine] {
        let before = old.split(separator: "\n").map(String.init), after = new.split(separator: "\n").map(String.init)
        let change = after.difference(from: before)
        var removed: [Int: String] = [:], added: Set<Int> = []
        for step in change {
            switch step {
            case .remove(let offset, let line, _): removed[offset] = line
            case .insert(let offset, _, _): added.insert(offset)
            }
        }
        var lines: [DetailLine] = [], from = 0, to = 0
        while from < before.count || to < after.count {
            if let line = removed[from], from < before.count { lines.append(DetailLine(.removed, line)); from += 1 }
            else if added.contains(to) { lines.append(DetailLine(.added, after[to])); to += 1 }
            else { from += 1; to += 1 }
        }
        return lines
    }

    // MARK: Version

    @concurrent private static func installedClaude() async -> [Int]? {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        guard let tool = ["\(home)/.local/bin/claude", "/opt/homebrew/bin/claude", "/usr/local/bin/claude"]
            .first(where: FileManager.default.isExecutableFile), let text = await Subprocess.output(tool, ["--version"], timeout: .seconds(5)),
              let found = text.firstMatch(of: /(\d+)\.(\d+)\.(\d+)/) else { return nil }
        return [found.1, found.2, found.3].compactMap { Int($0) }
    }
}
