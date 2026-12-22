// notchdeck-hook <claude|codex> [ask | limits [pass]]
//
// Agents run this for each event. It hands the event to NotchDeck and ends. With "ask" it waits for
// an answer and prints it. If the app is not running it prints nothing and the agent carries on as
// if it were not there. It never fails, because a failure would show up in the agent.
//
// With "limits" it runs as Claude Code's status line. Of all that gets, it hands over how much of the
// subscription is used, and nothing else. It prints nothing, or with "pass" its input unchanged, for
// the status line that was there before.
import Foundation

signal(SIGPIPE, SIG_IGN)
let arguments = CommandLine.arguments.dropFirst()
var input = FileHandle.standardInput.readDataToEndOfFile()
let isLimits = arguments.contains("limits")
if isLimits, arguments.contains("pass") {
    // First, and closed at once: the other status line waits for the end of its input.
    try? FileHandle.standardOutput.write(contentsOf: input)
    // Not just closed, or the socket below would become the standard output.
    dup2(open("/dev/null", O_WRONLY), STDOUT_FILENO)
}
guard let agent = arguments.first else { exit(0) }
if isLimits {
    guard let all = (try? JSONSerialization.jsonObject(with: input)) as? [String: Any], let limits = all["rate_limits"] as? [String: Any],
          let small = try? JSONSerialization.data(withJSONObject: ["rate_limits": limits]) else { exit(0) }
    input = small
}
let waits = arguments.contains("ask")
let environment = ProcessInfo.processInfo.environment

let path = environment["NOTCHDECK_SOCKET"] ?? NSHomeDirectory() + "/Library/Application Support/NotchDeck/agents.sock"
var address = sockaddr_un()
address.sun_family = sa_family_t(AF_UNIX)
let room = MemoryLayout.size(ofValue: address.sun_path)
guard path.utf8.count < room else { exit(0) }
withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: path.utf8) }
let socket = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
let connected = withUnsafePointer(to: &address) { pointer in
    pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(socket, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
}
guard connected == 0 else { exit(0) }

/// The agent itself: the first parent that is not a shell.
func agentProcess() -> (pid: pid_t, tty: String?) {
    let shells: Set = ["sh", "bash", "zsh", "dash", "fish", "env"]
    var pid = getppid(), tty: String?
    for _ in 0..<6 where pid > 1 {
        var info = proc_bsdinfo()
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, Int32(MemoryLayout<proc_bsdinfo>.size)) > 0 else { break }
        if tty == nil, info.e_tdev != UInt32.max, let name = devname(dev_t(bitPattern: info.e_tdev), S_IFCHR) { tty = String(cString: name) }
        let name = withUnsafeBytes(of: info.pbi_comm) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        guard shells.contains(name) else { break }
        pid = pid_t(info.pbi_ppid)
    }
    return (pid, tty)
}

// Only what says which window this is. An environment often holds secrets.
let wanted = ["__CFBundleIdentifier", "TERM_PROGRAM", "ITERM_SESSION_ID", "WEZTERM_PANE", "WEZTERM_UNIX_SOCKET", "KITTY_WINDOW_ID", "KITTY_LISTEN_ON",
              "TMUX", "TMUX_PANE"]
let process = agentProcess()
var header: [String: Any] = ["agent": agent, "waits": waits, "length": input.count, "pid": Int(process.pid),
                             "env": environment.filter { wanted.contains($0.key) }]
header["tty"] = process.tty
if isLimits { header = ["agent": agent, "waits": false, "length": input.count, "limits": true] }
guard var message = try? JSONSerialization.data(withJSONObject: header) else { exit(0) }
message.append(UInt8(ascii: "\n"))
message.append(input)

let sent = message.withUnsafeBytes { bytes in
    var offset = 0
    while offset < bytes.count {
        let count = write(socket, bytes.baseAddress! + offset, bytes.count - offset)
        if count < 0, errno == EINTR { continue }
        guard count > 0 else { return false }
        offset += count
    }
    return true
}
guard sent else { exit(0) }
if !waits {
    // The app hangs up once it has read the message. Leaving earlier can lose it, because the system
    // may report the connection as gone before its content. An app that hangs must not hold up the agent.
    // Nor may it hold up a status line, where the next one says the same again.
    var limit = isLimits ? timeval(tv_sec: 0, tv_usec: 300_000) : timeval(tv_sec: 2, tv_usec: 0), byte: UInt8 = 0
    setsockopt(socket, SOL_SOCKET, SO_RCVTIMEO, &limit, socklen_t(MemoryLayout<timeval>.size))
    _ = read(socket, &byte, 1)
    exit(0)
}

var answer = Data(), buffer = [UInt8](repeating: 0, count: 65536)
while true {
    let count = read(socket, &buffer, buffer.count)
    if count < 0, errno == EINTR { continue }
    guard count > 0 else { break }
    answer.append(contentsOf: buffer[..<count])
}
FileHandle.standardOutput.write(answer)
