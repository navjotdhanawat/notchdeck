import AppKit
import Testing
@testable import NotchServices

private func message(_ body: [String: Any], agent: String = "claude", header: [String: Any] = [:]) -> AgentMessage? {
    let base: [String: Any] = ["session_id": "s1", "cwd": "/work/shop"]
    let head: [String: Any] = ["agent": agent, "pid": 42, "tty": "ttys003", "env": ["__CFBundleIdentifier": "com.apple.Terminal", "TERM_PROGRAM": "x"]]
    return AgentFormat.message(id: UUID(), header: try! JSONSerialization.data(withJSONObject: head.merging(header) { $1 }),
                               payload: try! JSONSerialization.data(withJSONObject: base.merging(body) { $1 }))
}
private func request(_ tool: String, _ input: [String: Any], agent: String = "claude", suggestions: [[String: Any]] = []) -> AgentRequest? {
    let found = message(["hook_event_name": "PermissionRequest", "tool_name": tool, "tool_input": input, "permission_suggestions": suggestions], agent: agent)
    guard case .asks(let request)? = found?.event else { return nil }
    return request
}
private func decision(_ answer: AgentDecision, to request: AgentRequest?) -> [String: Any]? {
    guard let request, let data = AgentFormat.reply(answer, to: request),
          let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let output = root["hookSpecificOutput"] as? [String: Any], output["hookEventName"] as? String == "PermissionRequest" else { return nil }
    return output["decision"] as? [String: Any]
}

struct AgentFormatTests {
    @Test func eventsCarryTheSessionAndItsPlace() throws {
        let found = try #require(message(["hook_event_name": "UserPromptSubmit", "prompt": "Fix the login"]))
        #expect(found.event == .prompted("Fix the login") && found.session == "s1" && found.folder == "/work/shop" && found.process == 42)
        #expect(found.place == SessionPlace(bundleID: "com.apple.Terminal", tty: "ttys003", variables: ["TERM_PROGRAM": "x"], folder: "/work/shop"))
        #expect(message(["hook_event_name": "Stop", "last_assistant_message": "Done."])?.event == .finished("Done.", running: []))
        // As Claude Code 2.1.353 sends it.
        #expect(message(["hook_event_name": "Stop", "last_assistant_message": "Started.", "session_crons": [["id": "c", "prompt": "x"]], "background_tasks": [
            ["id": "a", "type": "shell", "status": "running", "description": "Wait a bit", "command": "sleep 12"], ["id": "b", "type": "shell", "status": "completed", "description": "Old"],
            ["id": "c", "type": "monitor", "status": "running", "description": "", "command": "tail -f\nlog"]]])?.event == .finished("Started.", running: ["Wait a bit", "tail -f log", "a planned wake-up"]))
        #expect(message(["hook_event_name": "UserPromptSubmit", "prompt": "<task-notification>\n<status>completed</status>\n<summary>Background command \"Wait a bit\" completed</summary>\n</task-notification>"])?.event
            == .woken("Background command \"Wait a bit\" completed"))
        #expect(message(["hook_event_name": "PreToolUse", "tool_name": "Read", "tool_input": ["file_path": "/work/shop/a/b.swift"], "agent_id": "h"])?.isFromHelper == true)
    }

    @Test func whatMeansNothingIsIgnored() {
        #expect(message(["hook_event_name": "PreCompact"]) == nil)
        #expect(message(["hook_event_name": "Notification", "notification_type": "idle_prompt", "message": "x"]) == nil)
        #expect(message(["hook_event_name": "Stop"], agent: "other") == nil)
        #expect(message(["hook_event_name": "Stop", "session_id": ""]) == nil)
        #expect(AgentFormat.message(id: UUID(), header: Data("{".utf8), payload: Data()) == nil)
    }

    @Test(arguments: [
        ("Bash", ["command": "npm test\n--watch"], "Runs npm test --watch"), ("Edit", ["file_path": "/work/shop/src/a.ts"], "Edits src/a.ts"),
        ("Read", ["file_path": "/etc/hosts"], "Reads /etc/hosts"), ("mcp__github__create_issue", [:], "Uses github: create issue"), ("Odd", [:], "Uses Odd"),
    ]) func activities(tool: String, input: [String: String], words: String) {
        #expect(AgentFormat.activity(tool, input, "/work/shop") == words)
    }

    @Test func aCommandIsDescribedInWordsButAskedAboutExactly() {
        let input = ["command": "sed -n 1p \(NSHomeDirectory())/a", "description": "Read the first line"]
        #expect(AgentFormat.activity("Bash", input, "") == "Read the first line")
        #expect(AgentFormat.activity("Bash", input, "", exact: true) == "Runs sed -n 1p ~/a")
    }

    @Test(arguments: [
        ("Fix it", "Fix it"), ("<agent-message from=\"a0\">\nsee <b>brief</b>\n</agent-message>", ""),
        ("<task-notification>\n<task-id>x</task-id>\n</task-notification>\nGo on", "Go on"),
        ("[SYSTEM NOTIFICATION - NOT USER INPUT]\nx", ""), ("<agent-message from=\"a", "<agent-message from=\"a"),
        ("<agent-message from=\"a\">cut off", ""), ("Center the <div> in <my-card> please", "Center the <div> in <my-card> please"), ("a < b and c > d", "a < b and c > d"),
    ]) func promptsWithoutNotesFromAgents(prompt: String, words: String) { #expect(AgentFormat.typed(prompt) == words) }

    @Test func aCommandIsShownWhole() {
        let command = (1...80).map { "echo \($0)" }.joined(separator: "\n")
        guard case .tool(let lines, nil)? = request("Bash", ["command": command])?.content else { return #expect(Bool(false)) }
        #expect(lines.count == 80 && lines.last?.text == "echo 80")
    }

    @Test func hiddenCharactersAreWrittenOut() {
        guard case .tool(let lines, _)? = request("Bash", ["command": "rm a\u{202E}txt\u{1B}[2K"])?.content else { return #expect(Bool(false)) }
        #expect(lines.map(\.text) == ["rm a⟨U+202E⟩txt⟨U+1B⟩[2K"])
        #expect(AgentFormat.visible("Grüße 👩‍💻\tok") == "Grüße 👩‍💻\tok")
    }

    @Test func editsShowBothSides() {
        guard case .tool(let lines, _)? = request("Edit", ["file_path": "/work/shop/a.txt", "old_string": "one", "new_string": "two\nthree"])?.content else { return #expect(Bool(false)) }
        #expect(lines == [DetailLine(.plain, "a.txt"), DetailLine(.removed, "one"), DetailLine(.added, "two"), DetailLine(.added, "three")])
    }

    @Test func allowAndDeny() {
        let ask = request("Bash", ["command": "ls"])
        #expect(decision(.allow, to: ask)?.count == 1 && decision(.allow, to: ask)?["behavior"] as? String == "allow")
        #expect(decision(.deny("No"), to: ask)?["message"] as? String == "No")
        #expect(AgentFormat.reply(.leave, to: ask!) == nil)
        #expect(decision(.allowAlways, to: ask) == nil, "nothing was offered, so nothing is remembered")
    }

    @Test func alwaysSendsBackExactlyWhatWasOffered() throws {
        let rule: [String: Any] = ["type": "addRules", "behavior": "allow", "destination": "localSettings", "rules": [["toolName": "Bash", "ruleContent": "npm test:*"]]]
        let ask = request("Bash", ["command": "npm test"], suggestions: [["type": "setMode", "mode": "bypassPermissions", "destination": "session"], rule])
        guard case .tool(_, let name)? = ask?.content else { return #expect(Bool(false)) }
        #expect(name == "Bash(npm test:*) in this project")
        let sent = try #require(decision(.allowAlways, to: ask)?["updatedPermissions"] as? [NSDictionary])
        #expect(sent == [rule as NSDictionary])
    }

    @Test func questionsComeBackWithAnswers() throws {
        let input: [String: Any] = ["questions": [["question": "Tea?", "header": "D", "multiSelect": false, "options": [["label": "Yes", "description": "y"], ["label": "No"]]]]]
        let ask = request("AskUserQuestion", input)
        guard case .questions(let questions)? = ask?.content else { return #expect(Bool(false)) }
        #expect(questions.map(\.text) == ["Tea?"] && questions[0].options.map(\.label) == ["Yes", "No"])
        let updated = try #require(decision(.answers(["Tea?": "No"]), to: ask)?["updatedInput"] as? [String: Any])
        #expect(updated["answers"] as? [String: String] == ["Tea?": "No"] && (updated["questions"] as? [Any])?.count == 1)
    }

    @Test func plansGoBackWithTheirInput() {
        let ask = request("ExitPlanMode", ["plan": "1. Do it", "planFilePath": "/p.md"])
        #expect(ask?.content == .plan("1. Do it"))
        #expect((decision(.allow, to: ask)?["updatedInput"] as? [String: String])?["planFilePath"] == "/p.md")
    }

    @Test func codexGetsNoExtraFields() {
        let ask = request("Bash", ["command": "ls"], agent: "codex")
        #expect(decision(.allow, to: ask)?.keys.sorted() == ["behavior"])
        #expect(decision(.allowAlways, to: ask) == nil)
    }

    @Test func theSameCallIsRecognised() {
        let one = ToolUse(name: "Bash", activity: "", input: "a"), two = ToolUse(name: "Bash", activity: "", input: "b")
        #expect(one.isSameCall(as: one) && !one.isSameCall(as: two))
        #expect(ToolUse(name: "AskUserQuestion", activity: "", input: "a").isSameCall(as: ToolUse(name: "AskUserQuestion", activity: "", input: "b")))
    }
}

struct SessionOpenerTests {
    let app = URL(filePath: "/Applications/Some.app")
    @Test func valuesAreCheckedAndNeverPartOfAScript() {
        let good = SystemSessionOpener.step(for: SessionPlace(bundleID: "com.googlecode.iterm2", variables: ["ITERM_SESSION_ID": "w0t1p0:AB-12"]), app: app)
        #expect(good?.arguments.suffix(2) == ["AB-12", ""] && good?.arguments[1].contains("AB-12") == false)
        #expect(SystemSessionOpener.step(for: SessionPlace(bundleID: "com.googlecode.iterm2", variables: ["ITERM_SESSION_ID": "x\" & quit"]), app: app) == nil)
        #expect(SystemSessionOpener.step(for: SessionPlace(bundleID: "com.apple.Terminal", tty: "ttys003"), app: app)?.arguments.last == "/dev/ttys003")
        #expect(SystemSessionOpener.step(for: SessionPlace(bundleID: "com.github.wez.wezterm", variables: ["WEZTERM_PANE": "7"]), app: app)?.arguments == ["cli", "activate-pane", "--pane-id", "7"])
        #expect(SystemSessionOpener.step(for: SessionPlace(bundleID: "com.mitchellh.ghostty", tty: "ttys3\" & quit"), app: app) == nil)
        let ghostty = SystemSessionOpener.step(for: SessionPlace(bundleID: "com.mitchellh.ghostty", tty: "ttys004", folder: "/work/a\"b"), app: app)
        #expect(ghostty?.arguments.suffix(2) == ["/dev/ttys004", "/work/a\"b"] && ghostty?.arguments[1].contains("ttys004") == false)
    }

    /// The scripts of terminals that are here. A script for one that is not cannot be compiled.
    @Test(arguments: ["com.googlecode.iterm2", "com.apple.Terminal", "com.mitchellh.ghostty"]) func scriptsCompile(_ terminal: String) async throws {
        guard NSWorkspace.shared.urlForApplication(withBundleIdentifier: terminal) != nil else { return }
        let step = try #require(SystemSessionOpener.step(for: SessionPlace(bundleID: terminal, tty: "ttys999"), app: app))
        let out = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).scpt")
        defer { try? FileManager.default.removeItem(at: out) }
        #expect(await Subprocess.output("/usr/bin/osacompile", ["-o", out.path, "-e", step.arguments[1]], timeout: .seconds(20)) != nil)
    }
}

struct TmuxTests {
    @Test func theAddressIsChecked() {
        func address(_ tmux: String, _ pane: String) -> String? { Tmux.address(SessionPlace(variables: ["TMUX": tmux, "TMUX_PANE": pane])).map { "\($0.socket) \($0.pane)" } }
        #expect(address("/private/tmp/tmux-501/default,3259,0", "%5") == "/private/tmp/tmux-501/default %5")
        #expect(address("-oops,1,0", "%5") == nil && address("/tmp/x,1,0", "%5;kill-server") == nil)
        #expect(Tmux.address(SessionPlace()) == nil)
    }

    @Test func whoLooksAtTheSessionComesFirst() {
        let clients = Tmux.clients("300 11 /dev/ttys001 $1\n100 12 /dev/ttys002 $2\n200 13 /dev/ttys003 $2\nnonsense\n")
        #expect(clients.count == 3)
        #expect(Tmux.best(clients, for: "$2")?.process == 13)
        #expect(Tmux.best(clients, for: "$9")?.process == 11, "nobody shows it, so the one used last turns to it")
        #expect(Tmux.best([], for: "$1") == nil)
    }

    @Test func parentsAreFoundAlsoForRootsProcesses() {
        #expect(Tmux.parent(of: getpid()) == getppid())
        #expect(Tmux.parent(of: 1) == 0, "launchd belongs to root, as login does")
        #expect(Tmux.parent(of: 999_999) == nil)
    }
}

struct EditorWindowsTests {
    @Test func theWindowAroundTheSessionIsFound() async throws {
        let support = FileManager.default.temporaryDirectory.appending(path: "editor-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: support) }
        let storage = support.appending(path: "Code/User/globalStorage/storage.json"), workspace = support.appending(path: "all.code-workspace")
        try FileManager.default.createDirectory(at: storage.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(#"{"folders": [{"path": "api"}, {"path": "/work/lib"}]}"#.utf8).write(to: workspace)
        let open: [String: Any] = ["backupWorkspaces": [
            "folders": [["folderUri": "file:///work/my%20shop"], ["folderUri": "file:///work"], ["folderUri": "vscode-remote://ssh/work/my%20shop/src", "remoteAuthority": "ssh"]],
            "workspaces": [["id": "1", "configURIPath": workspace.absoluteString]], "emptyWindows": []]]
        try JSONSerialization.data(withJSONObject: open).write(to: storage)
        func find(_ folder: String, in app: String = "com.microsoft.VSCode") async -> String? {
            await EditorWindows.project(of: SessionPlace(bundleID: app, folder: folder), support: support)?.path
        }
        #expect(await find("/work/my shop/src") == "/work/my shop")
        #expect(await find("/work/my shopping") == "/work", "a name that only starts the same is another folder")
        #expect(await find("/work/lib/a") == workspace.path)
        #expect(await find(support.path + "/api/b") == workspace.path)
        #expect(await find("/elsewhere") == nil)

        // Opened through a link, while the agent names the real folder, or one that is gone.
        let real = support.appending(path: "real"), link = support.appending(path: "link")
        try FileManager.default.createDirectory(at: real, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)
        for folder in [real.path, real.path + "/gone", "/private" + real.path + "/gone"] {
            #expect(EditorWindows.closest(to: folder, among: [(link, link)]) == link)
        }
        #expect(EditorWindows.closest(to: "/private/tmp/no-such-\(real.lastPathComponent)/a", among: [(URL(filePath: "/tmp"), link)]) == link)
        #expect(await find("/work/my shop", in: "com.apple.Terminal") == nil)
        #expect(await find("/work/my shop", in: "com.todesktop.230313mzl4w4u92") == nil, "Cursor is not here")
    }
}

struct AgentHooksTests {
    let home = FileManager.default.temporaryDirectory.appending(path: "hooks-\(UUID().uuidString)")
    var settings: URL { home.appending(path: ".claude/settings.json") }
    var codex: URL { home.appending(path: ".codex/hooks.json") }

    func hooks(_ helper: String = "/Applications/NotchDeck.app/Contents/Helpers/notchdeck-hook", version: [Int]? = [2, 1, 353]) -> SystemAgentHooks {
        var hooks = SystemAgentHooks(home: home, helper: URL(filePath: helper), backups: home.appending(path: "backups"))
        hooks.claudeVersion = { version }
        return hooks
    }
    func put(_ text: String, at url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: url, atomically: true, encoding: .utf8)
    }
    let mine = """
        {
          "model": "opus",
          "zeta": 1.50,
          "hooks": {
            "Stop": [
              {
                "hooks": [
                  {
                    "type": "command",
                    "command": "say \\u0022done\\u0022 \\/ ok"
                  }
                ]
              }
            ]
          },
          "alpha": []
        }

        """

    @Test func connectingAddsOnlyOurLinesAndDisconnectingBringsTheFileBack() async throws {
        defer { try? FileManager.default.removeItem(at: home) }
        try put(mine, at: settings)
        try FileManager.default.setAttributes([.posixPermissions: 0o640], ofItemAtPath: settings.path)
        #expect(await hooks().connection(to: .claude) == .notConnected)
        let change = try await hooks().change(for: .claude, connecting: true, limits: nil)
        #expect(try String(contentsOf: settings, encoding: .utf8) == mine, "looking changes nothing")
        // A comma after the last old entry is the only line of theirs that is touched.
        #expect(change.lines.filter { $0.kind == .removed }.count <= 2)
        try await hooks().apply(change)
        #expect(await hooks().connection(to: .claude) == .connected)
        let text = try String(contentsOf: settings, encoding: .utf8)
        #expect(text.contains(#"say \u0022done\u0022 \/ ok"#) && text.contains("1.50") && text.contains("Interrupt"))
        #expect(try FileManager.default.attributesOfItem(atPath: settings.path)[.posixPermissions] as? Int == 0o640)
        try await hooks().apply(try await hooks().change(for: .claude, connecting: false, limits: nil))
        #expect(try String(contentsOf: settings, encoding: .utf8) == mine)
        #expect(try FileManager.default.contentsOfDirectory(atPath: home.appending(path: "backups").path).count == 2)
    }

    /// Codex 0.147 leaves out every hook marked async, so nothing but the end of a session arrived.
    @Test func codexGetsNoAsyncHooks() async throws {
        try put("{}", at: codex)
        try await hooks().apply(hooks().change(for: .codex, connecting: true, limits: nil))
        let text = try String(contentsOf: codex, encoding: .utf8)
        #expect(!text.contains("async") && text.contains("SessionStart") && text.contains("PermissionRequest"))
    }

    @Test func connectingTwiceChangesNothing() async throws {
        defer { try? FileManager.default.removeItem(at: home) }
        try put("{}", at: settings)
        try await hooks().apply(try await hooks().change(for: .claude, connecting: true, limits: nil))
        #expect(try await hooks().change(for: .claude, connecting: true, limits: nil).lines.isEmpty)
    }

    @Test func aCopyThatIsGoneIsNotJustAnotherVersion() async throws {
        defer { try? FileManager.default.removeItem(at: home) }
        try put("{}", at: settings)
        let helper = home.appending(path: "it's here/notchdeck-hook")
        try put("", at: helper)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: helper.path)
        try await hooks(helper.path).apply(try await hooks(helper.path).change(for: .claude, connecting: true, limits: nil))
        #expect(await hooks(helper.path).connection(to: .claude) == .connected)
        #expect(await hooks("/Applications/Other/notchdeck-hook").connection(to: .claude) == .outdated)
        try FileManager.default.removeItem(at: helper)
        #expect(await hooks("/Applications/Other/notchdeck-hook").connection(to: .claude) == .lost)
        // Connecting again is all it takes.
        try await hooks("/Applications/Other/notchdeck-hook").apply(try await hooks("/Applications/Other/notchdeck-hook").change(for: .claude, connecting: true, limits: nil))
        #expect(await hooks("/Applications/Other/notchdeck-hook").connection(to: .claude) == .connected)
    }

    @Test func olderClaudeVersionsGetNoEventTheyDoNotKnow() async throws {
        defer { try? FileManager.default.removeItem(at: home) }
        try put("{}", at: settings)
        for version in [[2, 1, 334], nil] {
            let change = try await hooks(version: version).change(for: .claude, connecting: true, limits: nil)
            #expect(!change.lines.contains { $0.text.contains("Interrupt") })
        }
        try await hooks(version: nil).apply(try await hooks(version: nil).change(for: .claude, connecting: true, limits: nil))
        #expect(await hooks().connection(to: .claude) == .connected)
    }

    @Test func hooksOfTheOldNotchDeckAreReplaced() async throws {
        defer { try? FileManager.default.removeItem(at: home) }
        try put(#"{"hooks":{"Stop":[{"matcher":"*","hooks":[{"type":"command","command":"\"/x/notch-bridge\" --agent codex Stop"},{"type":"command","command":"mine"}]}],"PreToolUse":[{"matcher":"*","hooks":[{"type":"command","command":"\"/x/notch-bridge\" --agent codex PreToolUse"}]}]}}"#, at: codex)
        let change = try await hooks().change(for: .codex, connecting: true, limits: nil)
        #expect(change.removesOldNotchDeck)
        try await hooks().apply(change)
        let text = try String(contentsOf: codex, encoding: .utf8)
        #expect(!text.contains("notch-bridge") && text.contains("\"mine\"") && !text.contains("Interrupt"))
    }

    @Test func aFileThatChangedOrIsBrokenIsLeftAlone() async throws {
        defer { try? FileManager.default.removeItem(at: home) }
        #expect(await hooks().connection(to: .claude) == .notInstalled)
        try put(mine, at: settings)
        let change = try await hooks().change(for: .claude, connecting: true, limits: nil)
        try put(#"{"model": "haiku"}"#, at: settings)
        await #expect(throws: SystemAgentHooks.Failure.self) { try await hooks().apply(change) }
        try put("{ // comment\n}", at: settings)
        guard case .blocked = await hooks().connection(to: .claude) else { return #expect(Bool(false)) }
        await #expect(throws: (any Error).self) { try await hooks().change(for: .claude, connecting: true, limits: nil) }
        try put(#"{"disableAllHooks": true}"#, at: settings)
        guard case .blocked = await hooks().connection(to: .claude) else { return #expect(Bool(false)) }
    }

    @Test func aLinkedSettingsFileStaysALink() async throws {
        defer { try? FileManager.default.removeItem(at: home) }
        let real = home.appending(path: "dotfiles/claude.json")
        try put("{}", at: real)
        try FileManager.default.createDirectory(at: settings.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: settings, withDestinationURL: real)
        try await hooks().apply(try await hooks().change(for: .claude, connecting: true, limits: nil))
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: settings.path) == real.path)
        #expect(try String(contentsOf: real, encoding: .utf8).contains("notchdeck-hook"))
    }

    @Test(arguments: ["{}", "[]", #"{"a":{"b":[1,-2e3,true,null,"x\"y\\"]},"":""}"#]) func jsonSurvives(_ text: String) throws {
        let again = try JSONText(Data(try JSONText(Data(text.utf8)).written().utf8))
        #expect(again == (try JSONText(Data(text.utf8))))
    }
}

/// What Claude Code runs for its status line, tried in a real shell.
struct StatusLineTests {
    let home = FileManager.default.temporaryDirectory.appending(path: "status-\(UUID().uuidString)")
    var settings: URL { home.appending(path: ".claude/settings.json") }
    var helper: URL { home.appending(path: "It's/notchdeck-hook") }
    func hooks() -> SystemAgentHooks {
        var hooks = SystemAgentHooks(home: home, helper: helper, backups: home.appending(path: "backups"))
        hooks.claudeVersion = { [2, 1, 353] }
        return hooks
    }
    func put(_ text: String) throws {
        try FileManager.default.createDirectory(at: settings.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: settings, atomically: true, encoding: .utf8)
    }
    func change(_ connecting: Bool, _ limits: Bool?) async throws { try await hooks().apply(try await hooks().change(for: .claude, connecting: connecting, limits: limits)) }
    func command() throws -> String? { try JSONText(Data(contentsOf: settings))["statusLine"]?["command"]?.text }
    /// Runs the status line as it is in the settings.
    func run(_ input: String) async throws -> String? {
        let file = home.appending(path: "input"); try input.write(to: file, atomically: true, encoding: .utf8)
        return await Subprocess.output("/bin/sh", ["-c", "( \(try #require(try command()))\n) < '\(file.path)'"], timeout: .seconds(5))
    }
    func installHelper() throws {
        try FileManager.default.createDirectory(at: helper.deletingLastPathComponent(), withIntermediateDirectories: true)
        try "#!/bin/sh\necho \"$@\" >> '\(home.path)/calls'\n[ \"$3\" = pass ] && cat\nexit 0\n".write(to: helper, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: helper.path)
    }

    @Test func anEmptyPlaceIsTakenAndGivenBack() async throws {
        defer { try? FileManager.default.removeItem(at: home) }
        try put("{\n  \"model\": \"opus\"\n}\n")
        try await change(true, nil)
        #expect(await hooks().connection(to: .claude) == .connected)
        #expect(try await run("{}") == "", "without the app it says nothing and does not fail")
        try installHelper()
        #expect(try await run("{}") == "")
        #expect(try String(contentsOf: home.appending(path: "calls"), encoding: .utf8) == "claude limits\n")
        try await change(true, false)
        #expect(await hooks().connection(to: .claude) == .connectedWithoutLimits)
        #expect(try command() == nil)
        try await change(false, nil)
        #expect(try String(contentsOf: settings, encoding: .utf8) == "{\n  \"model\": \"opus\"\n}\n")
    }

    @Test(arguments: ["cat", "x=$(cat); printf '%s' \"$x\" # a comment", "cat | sed 's/a/b/' ; true"]) func oneThatIsThereIsOnlyTouchedWhenAsked(_ mine: String) async throws {
        defer { try? FileManager.default.removeItem(at: home) }
        let before = JSONText.object([.init(key: "statusLine", value: .object([.init(key: "type", value: .string("command")), .init(key: "command", value: .string(mine)), .init(key: "padding", value: .literal("2"))]))]).written() + "\n"
        try put(before)
        let alone = try await run("{\"n\":1}")
        try await change(true, nil)
        #expect(try command() == mine)
        #expect(await hooks().connection(to: .claude) == .connectedWithoutLimits)
        try await change(true, true)
        #expect(await hooks().connection(to: .claude) == .connected)
        #expect(try await run("{\"n\":1}") == alone, "also once the app was deleted")
        try installHelper()
        #expect(try await run("{\"n\":1}") == alone)
        #expect(try String(contentsOf: home.appending(path: "calls"), encoding: .utf8) == "claude limits pass\n")
        try await change(true, nil)
        #expect(await hooks().connection(to: .claude) == .connected, "connecting again keeps the choice")
        try await change(false, nil)
        #expect(try String(contentsOf: settings, encoding: .utf8) == before)
    }

    @Test func anUnknownFormIsLeftAlone() async throws {
        defer { try? FileManager.default.removeItem(at: home) }
        try put(#"{"statusLine": {"type": "future"}}"#)
        await #expect(throws: SystemAgentHooks.Failure.self) { try await hooks().change(for: .claude, connecting: true, limits: true) }
        try await change(true, nil)
        #expect(try JSONText(Data(contentsOf: settings))["statusLine"]?["type"]?.text == "future")
    }
}

struct LimitTests {
    @Test func claudeSaysWhatIsUsed() {
        let found = LimitFormat.claude(Data(#"{"rate_limits": {"five_hour": {"used_percentage": 23.5, "resets_at": 1738425600}, "seven_day": {"used_percentage": null}, "other": 1}}"#.utf8))
        #expect(found == [AgentLimit(minutes: 300, used: 23.5, resets: Date(timeIntervalSince1970: 1_738_425_600))])
        #expect(found[0].left == 76 && AgentLimit(minutes: 1, used: 130, resets: nil).left == 0)
        #expect(LimitFormat.claude(Data("{}".utf8)).isEmpty && LimitFormat.claude(Data("x".utf8)).isEmpty)
    }

    @Test func theNewestLimitsOfThePlanCount() throws {
        func line(_ used: Double, id: String = "codex") -> String {
            #"{"type":"event_msg","payload":{"type":"token_count","rate_limits":{"limit_id":"\#(id)","primary":{"used_percent":\#(used),"window_minutes":300,"resets_at":1738425600},"secondary":null}}}"#
        }
        let none = #"{"type":"event_msg","payload":{"type":"token_count","rate_limits":{"limit_id":"codex","primary":null,"secondary":null}}}"#
        let quote = #"{"type":"response_item","payload":{"type":"message","text":"\"rate_limits\""}}"#
        let file = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).jsonl")
        defer { try? FileManager.default.removeItem(at: file) }
        try ([String(repeating: "x", count: 5000), line(10), line(40), line(99, id: "one-model"), none, quote].joined(separator: "\n") + "\n").write(to: file, atomically: true, encoding: .utf8)
        let end = try #require(LimitFormat.end(of: file, bytes: 1200))
        #expect(end.count == 1200 && LimitFormat.codex(end)?.map(\.left) == [60])
        #expect(LimitFormat.codex(Data(none.utf8)) == nil)
    }

    @Test func onlyASessionFileIsRead() {
        func file(_ event: String, _ path: String) -> URL? { LimitFormat.codexFile(Data(#"{"hook_event_name":"\#(event)","transcript_path":"\#(path)"}"#.utf8)) }
        #expect(file("Stop", "/a/b.jsonl")?.path == "/a/b.jsonl")
        #expect(file("PreToolUse", "/a/b.jsonl") == nil && file("Stop", "/etc/passwd") == nil && file("Stop", "b.jsonl") == nil)
    }
}
