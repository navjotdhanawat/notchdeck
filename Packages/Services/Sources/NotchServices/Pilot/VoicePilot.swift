#if DEBUG
import Foundation

/// Something Pilot may only do after a yes.
public nonisolated struct PilotQuestion: Equatable, Sendable {
    public let title: String
    public let detail: String
    /// What the button for yes says.
    public let yes: String
    public init(title: String, detail: String, yes: String) {
        self.title = title
        self.detail = detail
        self.yes = yes
    }
}

public nonisolated enum PilotEvent: Equatable, Sendable {
    /// Everything heard so far.
    case heard(String)
    case thinking
    /// Starts a step. The one before it is done.
    case step(String)
    /// Waits for `answer`.
    case question(PilotQuestion)
    case finished(String)
}

/// Listens, then does what was asked for.
@MainActor public protocol VoicePilot: AnyObject {
    var examples: [String] { get }
    /// Ends when the request is done. Leaving the stream stops the work.
    /// - Parameter request: `nil` listens for one.
    func run(_ request: String?) -> AsyncStream<PilotEvent>
    func answer(_ yes: Bool)
}

/// Plays three scripts. It does not listen, opens nothing and touches nothing.
public final class SimulatedPilot: VoicePilot {
    private struct Script {
        let request: String
        let before: [String]
        let question: PilotQuestion?
        let after: [String]
    }

    private static let scripts = [
        Script(request: "Go to Amazon and add a USB-C cable to my cart",
               before: ["Open amazon.com", "Search for a USB-C cable", "Compare the first results"],
               question: PilotQuestion(title: "Add this cable to your cart?", detail: "USB-C cable, 2 m, $12.99. Nothing is bought.", yes: "Add to Cart"),
               after: ["Add it to the cart"]),
        Script(request: "Write to Sam that I am ten minutes late",
               before: ["Open Messages", "Find Sam", "Write the message"],
               question: PilotQuestion(title: "Send this to Sam?", detail: "“Sorry, I am ten minutes late.”", yes: "Send"),
               after: ["Send it"]),
        Script(request: "Turn on Dark Mode", before: ["Open System Settings", "Go to Appearance", "Choose Dark"], question: nil, after: []),
    ]

    private let pace: Double
    private var next = 0
    private var reply: AsyncStream<Bool>.Continuation?

    /// - Parameter pace: 1 is for people. Tests go faster.
    public init(pace: Double = 1) { self.pace = pace }

    public var examples: [String] { Self.scripts.map(\.request) }

    public func run(_ request: String?) -> AsyncStream<PilotEvent> {
        let script: Script
        if let request {
            script = Self.scripts.first { $0.request == request } ?? Self.scripts[0]
        } else {
            script = Self.scripts[next % Self.scripts.count]
            next += 1
        }
        let (events, out) = AsyncStream<PilotEvent>.makeStream()
        let work = Task { [weak self] in
            try? await self?.play(script, listens: request == nil, to: out)
            out.finish()
        }
        out.onTermination = { _ in work.cancel() }
        return events
    }

    public func answer(_ yes: Bool) {
        reply?.yield(yes)
        reply = nil
    }

    private func play(_ script: Script, listens: Bool, to out: AsyncStream<PilotEvent>.Continuation) async throws {
        if listens {
            try await wait(1.0)
            var heard: [Substring] = []
            for word in script.request.split(separator: " ") {
                heard.append(word)
                out.yield(.heard(heard.joined(separator: " ")))
                try await wait(0.22)
            }
            try await wait(0.5)
        } else {
            out.yield(.heard(script.request))
        }
        out.yield(.thinking)
        try await wait(1.6)
        try await take(script.before, to: out)
        if let question = script.question {
            let (answers, reply) = AsyncStream<Bool>.makeStream()
            self.reply = reply
            out.yield(.question(question))
            var yes = false
            for await answer in answers { yes = answer; break }
            try Task.checkCancellation()
            guard yes else {
                out.yield(.finished("Stopped there, as you said."))
                return
            }
        }
        try await take(script.after, to: out)
        out.yield(.finished("Done."))
    }

    private func take(_ steps: [String], to out: AsyncStream<PilotEvent>.Continuation) async throws {
        for step in steps {
            out.yield(.step(step))
            try await wait(1.5)
        }
    }

    private func wait(_ seconds: Double) async throws { try await Task.sleep(for: .seconds(seconds * pace)) }
}
#endif
