import Foundation

/// Claude Code has room for one status line, and only that is told how much of the subscription is left.
/// One that is there already keeps working: it gets the same input, and what it prints is what shows.
nonisolated enum StatusLine {
    private static let before = "|| cat; } | {\n", after = "\n}"

    static func isOurs(_ line: JSONText?) -> Bool { line?["command"]?.text?.contains("/notchdeck-hook' claude limits") == true }

    /// `nil` when there is one in a form that is not known.
    static func with(_ line: JSONText?, helper: String) -> JSONText? {
        guard var line else {
            return .object([.init(key: "type", value: .string("command")), .init(key: "command", value: .string("[ ! -x \(helper) ] || \(helper) claude limits"))])
        }
        guard line["type"]?.text == "command", let command = line["command"]?.text, !command.isEmpty else { return nil }
        // Once the app was deleted, `cat` hands the input on.
        line["command"] = .string("{ [ -x \(helper) ] && \(helper) claude limits pass " + before + command + after)
        return line
    }

    /// What was there before ours. `nil` when there was nothing.
    static func without(_ line: JSONText?) -> JSONText? {
        guard isOurs(line), var line, let command = line["command"]?.text else { return line }
        guard let start = command.range(of: before), command.hasSuffix(after) else { return nil }
        line["command"] = .string(String(command[start.upperBound...].dropLast(after.count)))
        return line
    }
}
