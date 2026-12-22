import AppKit

/// Brings the window an agent runs in to the front.
@MainActor public protocol SessionOpening {
    func open(_ place: SessionPlace) async -> Bool
}

/// The exact tab in Terminal, iTerm2, WezTerm and kitty. Any other app just comes forward.
public struct SystemSessionOpener: SessionOpening {
    public init() {}

    public func open(_ place: SessionPlace) async -> Bool {
        guard let bundleID = place.bundleID, let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return false }
        if let step = Self.step(for: place, app: app) { await Self.run(step) }
        return (try? await NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())) != nil
    }

    nonisolated struct Step: Equatable, Sendable { let tool: String, arguments: [String] }

    /// Values from the environment are checked and passed as arguments, never put into a script.
    nonisolated static func step(for place: SessionPlace, app: URL) -> Step? {
        func value(_ name: String, _ allowed: Regex<Substring>) -> String? {
            place.variables[name].flatMap { $0.wholeMatch(of: allowed) == nil ? nil : $0 }
        }
        switch place.bundleID {
        case "com.googlecode.iterm2":
            guard let session = value("ITERM_SESSION_ID", /[A-Za-z0-9:-]+/)?.split(separator: ":").last else { return nil }
            return Step(tool: "/usr/bin/osascript", arguments: ["-e", iTermScript, String(session)])
        case "com.apple.Terminal":
            guard let tty = place.tty, tty.wholeMatch(of: /ttys[0-9]+/) != nil else { return nil }
            return Step(tool: "/usr/bin/osascript", arguments: ["-e", terminalScript, "/dev/" + tty])
        case "com.github.wez.wezterm":
            guard let pane = value("WEZTERM_PANE", /[0-9]+/) else { return nil }
            return Step(tool: app.path + "/Contents/MacOS/wezterm", arguments: ["cli", "activate-pane", "--pane-id", pane])
        case "net.kovidgoyal.kitty":
            // Works only when remote control is on, which is the owner's choice in kitty.
            guard let window = value("KITTY_WINDOW_ID", /[0-9]+/), let socket = value("KITTY_LISTEN_ON", /unix:[^\s]+/) else { return nil }
            return Step(tool: app.path + "/Contents/MacOS/kitty", arguments: ["@", "--to", socket, "focus-window", "--match", "id:" + window])
        default: return nil
        }
    }

    private nonisolated static let iTermScript = """
        on run argv
          tell application "iTerm2"
            repeat with w in windows
              repeat with t in tabs of w
                repeat with s in sessions of t
                  if (unique id of s) is (item 1 of argv) then
                    select w
                    select t
                    select s
                    return
                  end if
                end repeat
              end repeat
            end repeat
          end tell
        end run
        """
    private nonisolated static let terminalScript = """
        on run argv
          tell application "Terminal"
            repeat with w in windows
              repeat with t in tabs of w
                if (tty of t) is (item 1 of argv) then
                  set selected of t to true
                  set index of w to 1
                  return
                end if
              end repeat
            end repeat
          end tell
        end run
        """

    /// Up to a minute, because the first time macOS asks whether NotchDeck may control the terminal.
    @concurrent private nonisolated static func run(_ step: Step) async {
        guard FileManager.default.isExecutableFile(atPath: step.tool) else { return }
        _ = await Subprocess.output(step.tool, step.arguments, timeout: .seconds(60))
    }
}

nonisolated enum Subprocess {
    /// Standard output, or `nil` when the tool cannot run, fails or takes too long.
    static func output(_ tool: String, _ arguments: [String], timeout: Duration) async -> String? {
        let task = Process(), pipe = Pipe()
        task.executableURL = URL(filePath: tool)
        task.arguments = arguments
        task.standardInput = FileHandle.nullDevice
        task.standardOutput = pipe
        task.standardError = FileHandle.nullDevice
        let ends = AsyncStream<Void> { end in task.terminationHandler = { _ in end.finish() } }
        guard (try? task.run()) != nil else { return nil }
        let limit = Task { [pid = task.processIdentifier] in
            try await Task.sleep(for: timeout)
            kill(pid, SIGTERM)
        }
        for await _ in ends {}
        limit.cancel()
        guard task.terminationStatus == 0 else { return nil }
        return (try? pipe.fileHandleForReading.readToEnd()).flatMap { String(data: $0, encoding: .utf8) } ?? ""
    }
}
