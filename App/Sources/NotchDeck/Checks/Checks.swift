import AppKit
import NotchCore

/// Launch flags for scripts. They use made-up data in a temporary folder, never the owner's.
///   --selftest [folder]   drive the deck with simulated input, exit 0 when all pass
///   --soak <minutes>      use every card for a long time and watch memory
///   --agents <folder> <s> show a deck that allows what a real agent asks, see AgentCheck
///   --update [quietly]    look for an update while another app is in front, see UpdateCheck
///   --motion <folder>     film the deck opening, changing its page and closing, on every display
///   --pilot <folder>      install and run the Pilot mock, see PilotCheck. Debug builds only
///   --settings <folder>   photograph every page and state of Settings, see SettingsCheck. Debug builds only
///   --pet <folder>        wake the pet, take pictures and measure its cost, see PetCheck
///   --showcase <folder>   film a tour of the cards for the README, see tools/showcase
enum Checks {
    static func runIfAsked() -> Bool {
        let arguments = CommandLine.arguments
        func folder(after flag: String) -> URL? {
            guard let index = arguments.firstIndex(of: flag), arguments.indices.contains(index + 1) else { return nil }
            return URL(filePath: arguments[index + 1])
        }
        if arguments.contains("--selftest") {
            Task { exit(await SelfTest(shots: folder(after: "--selftest")).run() ? 0 : 1) }
            return true
        }
        if let folder = folder(after: "--motion") {
            Task { exit(await MotionFilm(folder: folder).run() ? 0 : 1) }
            return true
        }
        if let folder = folder(after: "--pet") {
            Task { exit(await PetCheck(folder: folder).run() ? 0 : 1) }
            return true
        }
        #if DEBUG
        if let folder = folder(after: "--settings") {
            Task { exit(await SettingsCheck(folder: folder).run() ? 0 : 1) }
            return true
        }
        if let folder = folder(after: "--pilot") {
            Task { exit(await PilotCheck(folder: folder).run() ? 0 : 1) }
            return true
        }
        #endif
        if let folder = folder(after: "--showcase") {
            Task { exit(await Showcase(folder: folder).run() ? 0 : 1) }
            return true
        }
        if let folder = folder(after: "--agents") {
            Task { exit(await AgentCheck(folder: folder, seconds: arguments.last.flatMap(Double.init) ?? 60).run() ? 0 : 1) }
            return true
        }
        if arguments.contains("--update") {
            Task { exit(await UpdateCheck().run() ? 0 : 1) }
            return true
        }
        if let index = arguments.firstIndex(of: "--soak") {
            let minutes = arguments.indices.contains(index + 1) ? Double(arguments[index + 1]) : nil
            Task { exit(await Soak(minutes: minutes ?? 30).run() ? 0 : 1) }
            return true
        }
        return false
    }
}

/// Collects results and prints one line per check.
final class Report {
    private(set) var passed = true
    var context: () -> String = { "" }
    func check(_ name: String, _ ok: Bool) {
        print(ok ? "PASS" : "FAIL", name, ok ? "" : "(\(context()))")
        if !ok { passed = false }
    }
}

func pause(_ milliseconds: Int) async { try? await Task.sleep(for: .milliseconds(milliseconds)) }

/// Waits for something to become true, up to `seconds`.
func until(_ seconds: Double = 2, _ condition: () -> Bool) async -> Bool {
    let end = ContinuousClock.now + .seconds(seconds)
    while ContinuousClock.now < end {
        if condition() { return true }
        await pause(10)
    }
    return condition()
}
