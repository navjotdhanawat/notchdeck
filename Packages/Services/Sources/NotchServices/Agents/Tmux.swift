import AppKit

/// A pane in tmux outlives the window it is shown in, so what the agent's environment says about its
/// terminal can be out of date. tmux knows who looks at it now.
nonisolated enum Tmux {
    enum Result: Equatable, Sendable { case notInTmux, nobodyWatches, shown(SessionPlace) }
    struct Client: Equatable, Sendable { let activity: Int, process: pid_t, tty: String, session: String }

    /// Turns to the agent's pane and says which terminal shows it.
    @concurrent static func show(_ place: SessionPlace) async -> Result {
        guard let (socket, pane) = address(place),
              let tool = ["/opt/homebrew/bin/tmux", "/usr/local/bin/tmux", "/opt/local/bin/tmux", NSHomeDirectory() + "/.nix-profile/bin/tmux"]
                .first(where: FileManager.default.isExecutableFile) else { return .notInTmux }
        func ask(_ arguments: [String]) async -> String? { await Subprocess.output(tool, ["-S", socket] + arguments, timeout: .seconds(5)) }
        guard let session = await ask(["display-message", "-p", "-t", pane, "#{session_id}"])?.trimmingCharacters(in: .whitespacesAndNewlines),
              session.wholeMatch(of: /\$[0-9]+/) != nil,
              let list = await ask(["list-clients", "-F", "#{client_activity} #{client_pid} #{client_tty} #{session_id}"]) else { return .notInTmux }
        guard let client = best(clients(list), for: session) else { return .nobodyWatches }
        _ = await ask(["select-window", "-t", pane, ";", "select-pane", "-t", pane, ";", "switch-client", "-c", client.tty, "-t", session])
        let app = await owner(of: client.process) ?? place.bundleID
        return .shown(SessionPlace(bundleID: app, tty: client.tty.replacing("/dev/", with: ""), folder: place.folder))
    }

    /// The server's socket and the pane, when both look as they should.
    static func address(_ place: SessionPlace) -> (socket: String, pane: String)? {
        guard let socket = place.variables["TMUX"]?.split(separator: ",").first.map(String.init), socket.hasPrefix("/"),
              let pane = place.variables["TMUX_PANE"], pane.wholeMatch(of: /%[0-9]+/) != nil else { return nil }
        return (socket, pane)
    }

    static func clients(_ list: String) -> [Client] {
        list.split(separator: "\n").compactMap { line in
            let parts = line.split(separator: " ").map(String.init)
            guard parts.count == 4, let activity = Int(parts[0]), let process = pid_t(parts[1]), parts[2].hasPrefix("/dev/") else { return nil }
            return Client(activity: activity, process: process, tty: parts[2], session: parts[3])
        }
    }

    /// One that shows the session already, otherwise the one used last.
    static func best(_ clients: [Client], for session: String) -> Client? {
        clients.max { ($0.session == session ? 1 : 0, $0.activity) < ($1.session == session ? 1 : 0, $1.activity) }
    }

    /// The app a process runs in: the first parent that is one.
    @MainActor static func owner(of process: pid_t) -> String? {
        var process = process
        for _ in 0..<12 where process > 1 {
            if let app = NSRunningApplication(processIdentifier: process), app.activationPolicy == .regular { return app.bundleIdentifier }
            guard let parent = parent(of: process) else { return nil }
            process = parent
        }
        return nil
    }

    /// Terminals start shells through `login`, which belongs to root. The short form is open to everyone.
    static func parent(of process: pid_t) -> pid_t? {
        var info = proc_bsdshortinfo()
        let size = Int32(MemoryLayout<proc_bsdshortinfo>.size)
        guard proc_pidinfo(process, PROC_PIDT_SHORTBSDINFO, 0, &info, size) == size else { return nil }
        return pid_t(info.pbsi_ppid)
    }
}
