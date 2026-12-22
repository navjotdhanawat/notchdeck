import Foundation

public nonisolated enum AgentKind: String, CaseIterable, Codable, Sendable {
    case claude, codex
    public var name: String { self == .claude ? "Claude Code" : "Codex" }
}

/// Where a session runs, as far as its environment says. Used only to bring it forward.
public nonisolated struct SessionPlace: Equatable, Sendable {
    public var bundleID: String?
    /// The terminal device, for example "ttys003".
    public var tty: String?
    /// What each terminal calls its own panes: a few known variables, never the whole environment.
    public var variables: [String: String]
    /// Where the agent works, for apps that know their windows by folder.
    public var folder: String
    public init(bundleID: String? = nil, tty: String? = nil, variables: [String: String] = [:], folder: String = "") {
        self.bundleID = bundleID
        self.tty = tty
        self.variables = variables
        self.folder = folder
    }
}

/// One use of a tool, as the agent describes it.
public nonisolated struct ToolUse: Equatable, Sendable {
    public let name: String
    /// Short and in words, for example "Runs npm test".
    public let activity: String
    /// The input with sorted keys, so the same call can be recognised again.
    let input: String

    public init(name: String, activity: String, input: String = "") {
        self.name = name
        self.activity = activity
        self.input = input
    }

    /// Questions come back with their answers added, so for those the name has to do.
    public func isSameCall(as other: ToolUse) -> Bool {
        name == other.name && (input == other.input || name == "AskUserQuestion" || name == "ExitPlanMode")
    }
}

public nonisolated struct AgentQuestion: Equatable, Sendable {
    public struct Option: Equatable, Sendable { public let label, detail: String }
    public let text: String
    public let options: [Option]
    public let allowsSeveral: Bool
}

/// Something an agent waits for. It asks in its own window at the same time, and the first answer counts.
public nonisolated struct AgentRequest: Identifiable, Equatable, Sendable {
    public enum Content: Equatable, Sendable {
        /// `always` names the rule the agent offers to remember.
        case tool(lines: [DetailLine], always: String?)
        case questions([AgentQuestion])
        case plan(String)
    }

    public let id: UUID
    public let agent: AgentKind
    public let tool: ToolUse
    public let content: Content
    let input: Data
    let rule: Data?
}

/// One line of what a tool is about to do.
public nonisolated struct DetailLine: Equatable, Sendable {
    public enum Kind: Sendable { case plain, added, removed }
    public let kind: Kind
    public let text: String
    public init(_ kind: Kind = .plain, _ text: String) { self.kind = kind; self.text = text }
}

public nonisolated enum AgentDecision: Equatable, Sendable {
    case allow, allowAlways
    case deny(String)
    /// Question text to answer.
    case answers([String: String])
    /// Say nothing. The agent keeps asking in its own window.
    case leave
}

public nonisolated struct AgentMessage: Equatable, Sendable {
    public enum Event: Equatable, Sendable {
        case started
        case prompted(String)
        /// Went on without the owner, for example because background work ended. Says why, if known.
        case woken(String)
        case willUse(ToolUse), didUse(ToolUse)
        case asks(AgentRequest)
        case needsInput(String)
        /// The turn is over. `running` names what goes on without it and will wake the agent again.
        case finished(String, running: [String])
        case failed(String)
        case interrupted
        case ended
    }

    public let agent: AgentKind
    public let session: String
    public let folder: String
    /// Set when a helper agent inside the session sent this.
    public let isFromHelper: Bool
    public let event: Event
    public let process: pid_t?
    public let place: SessionPlace

    public init(agent: AgentKind, session: String, folder: String, isFromHelper: Bool = false, event: Event,
                process: pid_t? = nil, place: SessionPlace = SessionPlace()) {
        self.agent = agent
        self.session = session
        self.folder = folder
        self.isFromHelper = isFromHelper
        self.event = event
        self.process = process
        self.place = place
    }
}

// MARK: Reading what a hook sends

/// Turns hook input into messages, and decisions into hook output. No system calls.
/// The formats are documented at code.claude.com/docs/en/hooks and learn.chatgpt.com/docs/hooks.
nonisolated enum AgentFormat {
    /// `nil` for events that change nothing here, and for anything that is not what it should be.
    static func message(id: UUID, header: Data, payload: Data) -> AgentMessage? {
        guard let head = object(header), let agent = (head["agent"] as? String).flatMap(AgentKind.init),
              let body = object(payload), let session = body["session_id"] as? String, !session.isEmpty,
              let name = body["hook_event_name"] as? String else { return nil }
        let folder = body["cwd"] as? String ?? ""
        guard let event = event(name, id: id, agent: agent, body: body, folder: folder) else { return nil }
        var variables = head["env"] as? [String: String] ?? [:]
        return AgentMessage(agent: agent, session: session, folder: folder, isFromHelper: body["agent_id"] is String, event: event,
                            process: (head["pid"] as? Int).flatMap(pid_t.init(exactly:)),
                            place: SessionPlace(bundleID: variables.removeValue(forKey: "__CFBundleIdentifier"),
                                                tty: head["tty"] as? String, variables: variables, folder: folder))
    }

    private static func event(_ name: String, id: UUID, agent: AgentKind, body: [String: Any], folder: String) -> AgentMessage.Event? {
        func text(_ key: String) -> String { body[key] as? String ?? "" }
        switch name {
        case "SessionStart": return .started
        case "UserPromptSubmit":
            let typed = typed(text("prompt"))
            guard typed.isEmpty else { return .prompted(typed) }
            return .woken(text("prompt").firstMatch(of: /(?s)<summary>(.*?)<\/summary>/).map { visible(String($0.1)) } ?? "")
        case "PreToolUse": return tool(body, folder).map { .willUse($0) }
        case "PostToolUse", "PostToolUseFailure": return tool(body, folder).map { .didUse($0) }
        case "PermissionRequest": return request(id: id, agent: agent, body: body, folder: folder).map { .asks($0) }
        case "Notification":
            let wanted = ["elicitation_dialog", "elicitation_url_dialog", "agent_needs_input"]
            return wanted.contains(text("notification_type")) ? .needsInput(text("message")) : nil
        case "Stop": return .finished(text("last_assistant_message"), running: running(body))
        case "StopFailure": return .failed(text("last_assistant_message").isEmpty ? text("error") : text("last_assistant_message"))
        case "Interrupt": return .interrupted
        case "SessionEnd": return .ended
        default: return nil
        }
    }

    /// Background work and wake-ups the session has planned itself, in the agent's words.
    private static func running(_ body: [String: Any]) -> [String] {
        let ended = ["completed", "failed", "killed", "stopped", "cancelled", "canceled"]
        let tasks = (body["background_tasks"] as? [[String: Any]] ?? []).filter { !ended.contains($0["status"] as? String ?? "") }
        return tasks.map { task in
            let words = ["description", "name", "command", "type"].lazy.compactMap { task[$0] as? String }.first { !$0.isEmpty }
            return visible((words ?? "a task").split(whereSeparator: \.isNewline).joined(separator: " "))
        } + (body["session_crons"] as? [[String: Any]] ?? []).map { _ in "a planned wake-up" }
    }

    private static func tool(_ body: [String: Any], _ folder: String, exact: Bool = false) -> ToolUse? {
        guard let name = body["tool_name"] as? String else { return nil }
        let input = body["tool_input"] as? [String: Any] ?? [:]
        return ToolUse(name: name, activity: activity(name, input, folder, exact: exact), input: String(decoding: data(input), as: UTF8.self))
    }

    private static func request(id: UUID, agent: AgentKind, body: [String: Any], folder: String) -> AgentRequest? {
        guard let tool = tool(body, folder, exact: true) else { return nil }
        let input = body["tool_input"] as? [String: Any] ?? [:]
        let rule = rule(in: body["permission_suggestions"])
        let content: AgentRequest.Content
        if agent == .claude, tool.name == "AskUserQuestion", let questions = questions(input) {
            content = .questions(questions)
        } else if agent == .claude, tool.name == "ExitPlanMode", let plan = input["plan"] as? String {
            content = .plan(visible(plan))
        } else {
            content = .tool(lines: lines(tool.name, input, folder), always: rule?.name)
        }
        return AgentRequest(id: id, agent: agent, tool: tool, content: content, input: data(input), rule: rule?.data)
    }

    private static func questions(_ input: [String: Any]) -> [AgentQuestion]? {
        guard let all = input["questions"] as? [[String: Any]], !all.isEmpty else { return nil }
        let found = all.compactMap { one -> AgentQuestion? in
            guard let text = one["question"] as? String, let options = one["options"] as? [[String: Any]] else { return nil }
            let named = options.compactMap { option in
                (option["label"] as? String).map { AgentQuestion.Option(label: $0, detail: option["description"] as? String ?? "") }
            }
            return named.isEmpty ? nil : AgentQuestion(text: text, options: named, allowsSeveral: one["multiSelect"] as? Bool ?? false)
        }
        // Half an answer would be worse than none.
        return found.count == all.count ? found : nil
    }

    /// The first thing the agent itself offers to remember, and only the harmless kinds: one rule that
    /// allows, or accepting edits until the session ends.
    private static func rule(in suggestions: Any?) -> (name: String, data: Data)? {
        for entry in suggestions as? [[String: Any]] ?? [] {
            let place = entry["destination"] as? String == "session" ? "until this session ends" : "in this project"
            if entry["type"] as? String == "addRules", entry["behavior"] as? String == "allow",
               let rules = entry["rules"] as? [[String: Any]], !rules.isEmpty {
                let names = rules.map { rule in
                    let tool = rule["toolName"] as? String ?? "?"
                    return (rule["ruleContent"] as? String).map { "\(tool)(\($0))" } ?? tool
                }
                let where_ = entry["destination"] as? String == "userSettings" ? "in every project" : place
                return (visible("\(names.joined(separator: ", ")) \(where_)"), data(entry))
            }
            if entry["type"] as? String == "setMode", entry["mode"] as? String == "acceptEdits", entry["destination"] as? String == "session" {
                return ("all file edits until this session ends", data(entry))
            }
        }
        return nil
    }

    // MARK: Words

    /// What the owner typed. Agents also send themselves notes this way, in tags such as
    /// `<task-notification>`. Those are left out, so nothing is left of a prompt that is only a note.
    static func typed(_ prompt: String) -> String {
        if prompt.hasPrefix("[SYSTEM NOTIFICATION") { return "" }
        let rest = prompt.replacing(/(?s)<([a-z]+(?:-[a-z]+)+)(?:\s[^>]*)?>.*?<\/\1>/, with: "").trimmingCharacters(in: .whitespacesAndNewlines)
        // One that was cut off before its end.
        return rest.prefixMatch(of: /<[a-z]+(?:-[a-z]+)+(?:\s[^>]*)?>/) == nil ? rest : ""
    }

    private static func short(_ path: String, _ folder: String) -> String {
        !folder.isEmpty && path.hasPrefix(folder + "/") ? String(path.dropFirst(folder.count + 1)) : (path as NSString).abbreviatingWithTildeInPath
    }

    /// - Parameter exact: a question names the command itself, never the agent's description of it.
    static func activity(_ name: String, _ input: [String: Any], _ folder: String, exact: Bool = false) -> String {
        func text(_ key: String) -> String? { (input[key] as? String).flatMap { $0.isEmpty ? nil : $0 } }
        let path = (text("file_path") ?? text("notebook_path") ?? text("path")).map { short($0, folder) }
        let words: String = switch name {
        case "Bash": (exact ? nil : text("description")) ?? "Runs \(text("command") ?? "a command")".replacing(NSHomeDirectory(), with: "~")
        case "Edit", "MultiEdit", "NotebookEdit": "Edits \(path ?? "a file")"
        case "Write": "Writes \(path ?? "a file")"
        case "apply_patch": "Edits files"
        case "Read": "Reads \(path ?? "a file")"
        case "Grep", "Glob": "Searches for \(text("pattern") ?? "something")"
        case "WebFetch": "Reads \(text("url") ?? "a web page")"
        case "WebSearch": "Searches the web for \(text("query") ?? "something")"
        case "Task", "Agent": "Asks a helper: \(text("description") ?? "a task")"
        case "AskUserQuestion": "Has a question"
        case "ExitPlanMode": "Has a plan"
        case _ where name.hasPrefix("mcp__"): "Uses " + name.dropFirst(5).replacing("__", with: ": ").replacing("_", with: " ")
        default: "Uses \(name)"
        }
        return visible(words.split(whereSeparator: \.isNewline).joined(separator: " "))
    }

    /// Everything the tool is about to do. Nothing is left out: this is what the owner agrees to.
    private static func lines(_ name: String, _ input: [String: Any], _ folder: String) -> [DetailLine] {
        func split(_ text: String, _ kind: DetailLine.Kind = .plain) -> [DetailLine] {
            text.split(separator: "\n", omittingEmptySubsequences: false).map { DetailLine(kind, visible(String($0))) }
        }
        func text(_ key: String) -> String? { input[key] as? String }
        if name == "Bash", let command = text("command") {
            return split(command) + (input["dangerouslyDisableSandbox"] as? Bool == true ? [DetailLine(.removed, "Runs outside the sandbox")] : [])
        }
        if name == "apply_patch", let patch = text("command") {
            return split(patch).map { DetailLine($0.text.hasPrefix("+") ? .added : $0.text.hasPrefix("-") ? .removed : .plain, $0.text) }
        }
        if name == "Edit", let path = text("file_path"), let old = text("old_string"), let new = text("new_string") {
            let everywhere = input["replace_all"] as? Bool == true ? ", everywhere it occurs" : ""
            return [DetailLine(.plain, visible(short(path, folder)) + everywhere)] + split(old, .removed) + split(new, .added)
        }
        if name == "Write", let path = text("file_path"), let content = text("content") {
            return [DetailLine(.plain, visible(short(path, folder)))] + split(content, .added)
        }
        if name == "WebFetch", let url = text("url") { return split(url) }
        return split(String(decoding: data(input, pretty: true), as: UTF8.self))
    }

    /// Characters that reorder or hide text are written out, so a command cannot look like another one.
    static func visible(_ text: String) -> String {
        guard text.unicodeScalars.contains(where: isHidden) else { return text }
        return text.unicodeScalars.map { isHidden($0) ? "⟨U+\(String($0.value, radix: 16, uppercase: true))⟩" : String($0) }.joined()
    }

    private static func isHidden(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.properties.generalCategory {
        case .control: scalar != "\n" && scalar != "\t"
        // Joins emoji and letters in ordinary writing.
        case .format: scalar.value != 0x200D && scalar.value != 0x200C
        case .lineSeparator, .paragraphSeparator: true
        default: false
        }
    }

    // MARK: Answering

    /// What the hook prints. `nil` prints nothing, which leaves the question to the agent's own window.
    static func reply(_ decision: AgentDecision, to request: AgentRequest) -> Data? {
        var answer: [String: Any]
        switch decision {
        case .leave: return nil
        case .deny(let message): answer = ["behavior": "deny", "message": message]
        case .allow:
            answer = ["behavior": "allow"]
            // Claude Code asks for the plan to be sent back. Codex refuses any extra field.
            if case .plan = request.content { answer["updatedInput"] = object(request.input) }
        case .allowAlways:
            guard request.agent == .claude, let rule = request.rule, let entry = object(rule) else { return nil }
            answer = ["behavior": "allow", "updatedPermissions": [entry]]
        case .answers(let answers):
            guard case .questions = request.content, var input = object(request.input) else { return nil }
            input["answers"] = answers
            answer = ["behavior": "allow", "updatedInput": input]
        }
        return data(["hookSpecificOutput": ["hookEventName": "PermissionRequest", "decision": answer]])
    }

    private static func object(_ data: Data) -> [String: Any]? { (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] }
    private static func data(_ object: [String: Any], pretty: Bool = false) -> Data {
        (try? JSONSerialization.data(withJSONObject: object, options: pretty ? [.sortedKeys, .withoutEscapingSlashes, .prettyPrinted] : [.sortedKeys, .withoutEscapingSlashes])) ?? Data()
    }
}
