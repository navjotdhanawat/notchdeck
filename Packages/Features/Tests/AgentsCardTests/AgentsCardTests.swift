import Foundation
@testable import NotchServices
import NotchCore
import Testing
@testable import AgentsCard

final class FakeLink: AgentLink {
    var receive: ((AgentSignal) -> Void)?
    var answers: [AgentDecision] = []
    func start(_ receive: @escaping (AgentSignal) -> Void) async throws { self.receive = receive }
    func stop() { receive = nil }
    func answer(_ request: AgentRequest, _ decision: AgentDecision) { answers.append(decision) }
}
struct FakeHooks: AgentConnecting {
    var claude = AgentConnection.notConnected
    func connection(to agent: AgentKind) async -> AgentConnection { agent == .claude ? claude : .notConnected }
    func change(for agent: AgentKind, connecting: Bool, limits: Bool?) async throws -> HookChange {
        HookChange(agent: agent, file: URL(filePath: "/x"), isConnecting: connecting, removesOldNotchDeck: false, lines: [], before: nil, after: Data())
    }
    func apply(_ change: HookChange) async throws {}
}
final class FakeOpener: SessionOpening {
    var opened = 0
    func open(_ place: SessionPlace) async -> Bool { opened += 1; return true }
}
final class Clock { var now = Date(timeIntervalSince1970: 1_000_000) }

private let bash = ToolUse(name: "Bash", activity: "Runs ls", input: "ls")
private func ask(_ content: AgentRequest.Content = .tool(lines: [], always: nil), tool: ToolUse = bash) -> AgentRequest {
    AgentRequest(id: UUID(), agent: .claude, tool: tool, content: content, input: Data(), rule: nil)
}
private func message(_ event: AgentMessage.Event, _ session: String = "a", process: pid_t? = 7, helper: Bool = false) -> AgentMessage {
    AgentMessage(agent: .claude, session: session, folder: "/work/\(session)", isFromHelper: helper, event: event, process: process)
}
private func question(_ text: String, several: Bool = false) -> AgentQuestion {
    AgentQuestion(text: text, options: [.init(label: "One", detail: ""), .init(label: "Two", detail: "")], allowsSeveral: several)
}

struct AgentBoardTests {
    let now = Date(timeIntervalSince1970: 1000)

    @Test func aTurnFromPromptToDone() {
        var board = AgentBoard()
        _ = board.apply(message(.started), at: now)
        #expect(board.sessions[0].state == .ready && board.sessions[0].name == "a")
        _ = board.apply(message(.prompted("\n# Fix **it**\nplease")), at: now)
        _ = board.apply(message(.willUse(bash)), at: now + 5)
        #expect(board.sessions[0].task == "Fix it" && board.sessions[0].note == "Runs ls" && board.working == 1)
        #expect(board.sessions[0].since == now, "a new tool is not a new state")
        guard case .finished = board.apply(message(.finished("All good.", running: [])), at: now + 9) else { return #expect(Bool(false)) }
        #expect(board.sessions[0].state == .done && board.sessions[0].note == "All good." && board.working == 0)
        _ = board.apply(message(.ended), at: now)
        #expect(board.sessions.isEmpty)
    }

    @Test func onlyTheSameCallSettlesAQuestion() {
        var board = AgentBoard()
        _ = board.apply(message(.asks(ask())), at: now)
        // Several tools can run at once.
        _ = board.apply(message(.willUse(ToolUse(name: "Read", activity: "", input: "x"))), at: now)
        _ = board.apply(message(.didUse(ToolUse(name: "Bash", activity: "", input: "other"))), at: now)
        #expect(board.pending.count == 1)
        _ = board.apply(message(.didUse(bash)), at: now)
        #expect(board.pending.isEmpty)
    }

    @Test(arguments: [AgentMessage.Event.finished("", running: []), .failed("x"), .interrupted, .prompted("next"), .ended]) func theEndOfATurnSettlesItsQuestions(_ event: AgentMessage.Event) {
        var board = AgentBoard()
        _ = board.apply(message(.asks(ask()), "a"), at: now)
        _ = board.apply(message(.asks(ask()), "b", process: 8), at: now)
        _ = board.apply(message(event, "a"), at: now)
        #expect(board.pending.map(\.session.session) == ["b"])
    }

    @Test func aTurnThatLeavesWorkRunningIsNotDone() {
        var board = AgentBoard()
        _ = board.apply(message(.prompted("Test it")), at: now)
        guard case .finished(let told) = board.apply(message(.finished("Started.", running: ["Memory test", "Server"])), at: now) else { return #expect(Bool(false)) }
        #expect(told.state == .background && told.note == "Still running: Memory test and 1 more")
        #expect(board.working == 0 && board.inBackground == 1)
        _ = board.apply(message(.woken("Memory test completed")), at: now + 9)
        #expect(board.working == 1 && board.sessions[0].task == "Test it" && board.sessions[0].note == "Memory test completed")
        #expect(board.apply(message(.finished("", running: ["Server"])), at: now + 10) == nil, "one background task after another is no news")
        _ = board.apply(message(.woken("")), at: now + 11)
        guard case .finished = board.apply(message(.finished("All good.", running: [])), at: now + 12) else { return #expect(Bool(false)) }
        #expect(board.sessions[0].state == .done && board.inBackground == 0)
    }

    @Test func aHelpersQuestionOutlivesTheTurn() {
        var board = AgentBoard()
        _ = board.apply(message(.prompted("x")), at: now)
        _ = board.apply(message(.asks(ask()), helper: true), at: now)
        _ = board.apply(message(.finished("", running: ["Helper"])), at: now)
        #expect(board.pending.count == 1)
        _ = board.apply(message(.woken("")), at: now)
        #expect(board.pending.count == 1)
        _ = board.apply(message(.finished("", running: ["Helper"])), at: now)
        _ = board.apply(message(.willUse(bash), helper: true), at: now)
        #expect(board.sessions[0].state == .background && board.sessions[0].note == "Runs ls")
        _ = board.apply(message(.finished("", running: [])), at: now)
        #expect(board.pending.isEmpty)
    }

    @Test func whatNeedsTheOwnerIsFirst() {
        var board = AgentBoard()
        _ = board.apply(message(.finished("", running: []), "done", process: 1), at: now + 3)
        _ = board.apply(message(.prompted("x"), "works", process: 2), at: now)
        _ = board.apply(message(.asks(ask()), "asks", process: 3), at: now)
        #expect(board.sorted.map(\.name) == ["asks", "works", "done"])
    }

    @Test func aDeadProcessTakesItsSessionsAlong() {
        var board = AgentBoard()
        _ = board.apply(message(.asks(ask()), "a", process: 7), at: now)
        _ = board.apply(message(.started, "b", process: 7), at: now)
        #expect(board.sessions.map(\.name) == ["b"] && board.pending.isEmpty, "/clear starts a new session in the same window")
        board.forget(7)
        #expect(board.sessions.isEmpty)
    }
}

@MainActor struct AgentsCardTests {
    let link = FakeLink(), opener = FakeOpener(), clock = Clock()
    let folder = FileManager.default.temporaryDirectory.appending(path: "agents-\(UUID().uuidString)")

    func card(showFor: Duration = .seconds(5), hooks: FakeHooks = FakeHooks(), sound: @escaping (Bool) -> Void = { _ in }) async throws -> AgentsCard {
        let card = AgentsCard(storage: folder, link: link, hooks: hooks, opener: opener, playSound: sound, now: { [clock] in clock.now }, showFor: showFor)
        try await card.start()
        return card
    }
    func send(_ message: AgentMessage) { link.receive?(.message(message)) }

    @Test func saysSoWhenAnAgentCanNoLongerReport() async throws {
        let card = try await card(hooks: FakeHooks(claude: .lost))
        #expect(card.lost == [.claude] && !card.isAnyConnected)
        #expect(card.live?.style == .below && card.live?.opensPage == true && card.flash?.name == "Claude Code")
        card.pageAppeared(byShortcut: false)
        #expect(card.live == nil, "told once")
        #expect(try await self.card(hooks: FakeHooks(claude: .outdated)).live == nil, "another copy reports just as well")
    }

    @Test func aNoteBetweenAgentsKeepsTheOwnersTask() async throws {
        let card = try await card()
        send(message(.prompted("Fix it")))
        send(message(.woken("")))
        #expect(card.board.sessions[0].task == "Fix it" && card.board.working == 1)
    }

    @Test func needingYouSoundsUnlikeFinishing() async throws {
        var heard: [Bool] = []
        let card = try await card(sound: { heard.append($0) })
        send(message(.finished("ok", running: [])))
        #expect(heard.isEmpty, "off until turned on")
        card.setSound(true)
        send(message(.asks(ask())))
        send(message(.finished("ok", running: [])))
        #expect(heard == [true, false])
    }

    @Test func aQuestionShowsUntilItIsAnswered() async throws {
        let card = try await card(showFor: .milliseconds(30))
        #expect(card.live == nil)
        let request = ask()
        send(message(.asks(request)))
        #expect(card.live?.style == .below && card.live?.opensPage == true && card.badge == 1)
        try await Task.sleep(for: .milliseconds(200))
        #expect(card.live == LiveInfo(urgency: 80, label: "a asks for you", opensPage: true))
        clock.now += 1
        card.answer(request.id, .allow)
        #expect(link.answers == [.allow] && card.badge == 0 && card.live?.urgency == 20)
    }

    @Test func aPressMeantForTheLastQuestionDoesNotAnswerTheNext() async throws {
        let card = try await card()
        let one = ask(), two = ask()
        send(message(.asks(one)))
        send(message(.asks(two)))
        clock.now += 1
        card.answer(one.id, .allow)
        card.answer(one.id, .allow)
        card.answer(two.id, .allow)
        #expect(link.answers.count == 1, "the second one just came forward")
        clock.now += 1
        card.answer(two.id, .deny("no"))
        #expect(link.answers == [.allow, .deny("no")])
    }

    @Test func severalQuestionsAreAnsweredTogether() async throws {
        let card = try await card()
        let request = ask(.questions([question("A?"), question("B?", several: true)]))
        send(message(.asks(request)))
        clock.now += 1
        card.pick(1, in: request.id)
        #expect(card.questionIndex == 1 && link.answers.isEmpty)
        clock.now += 1
        card.nextQuestion(request.id)
        #expect(link.answers.isEmpty, "nothing picked yet")
        card.pick(1, in: request.id); card.pick(0, in: request.id)
        card.nextQuestion(request.id)
        #expect(link.answers == [.answers(["A?": "Two", "B?": "One, Two"])])
    }

    @Test func leavingItShowsTheWindow() async throws {
        let card = try await card()
        let request = ask()
        send(message(.asks(request)))
        clock.now += 1
        card.answer(request.id, .leave)
        try await Task.sleep(for: .milliseconds(50))
        #expect(link.answers == [.leave] && opener.opened == 1 && card.board.sessions[0].state == .waiting)
    }

    @Test func aQuestionThatIsGoneLeavesThePage() async throws {
        let card = try await card()
        let request = ask()
        send(message(.asks(request)))
        link.receive?(.withdrawn(request.id))
        #expect(card.badge == 0 && card.current == nil)
    }

    @Test func soundIsOffUntilChosenAndRemembered() async throws {
        var played = 0
        let card = try await card { _ in played += 1 }
        send(message(.finished("", running: [])))
        #expect(played == 0)
        card.setSound(true)
        send(message(.finished("", running: [])))
        #expect(played == 1)
        card.stop()
        #expect(link.receive == nil && card.live == nil)
        try await card.start()
        #expect(card.playsSound)
        try? FileManager.default.removeItem(at: folder)
    }

    @Test func anAnswerInOwnWords() async throws {
        let card = try await card()
        let request = ask(.questions([question("A?"), question("B?", several: true)]))
        send(message(.asks(request)))
        card.write(in: request.id)
        #expect(!card.isWritingFeedback, "too soon to be meant for this one")
        clock.now += 1
        card.write(in: request.id)
        card.feedback = "  "
        card.sendWritten(request.id)
        #expect(card.questionIndex == 0 && !card.isAnswered, "nothing written is no answer")
        card.write(in: request.id)
        card.feedback = " Neither, use blue "
        card.sendWritten(request.id)
        #expect(card.questionIndex == 1 && link.answers.isEmpty)
        clock.now += 1
        card.pick(0, in: request.id)
        card.write(in: request.id)
        card.feedback = "Three"
        card.sendWritten(request.id)
        #expect(link.answers.isEmpty && card.isAnswered, "with several allowed there may be more to come")
        card.nextQuestion(request.id)
        #expect(link.answers == [.answers(["A?": "Neither, use blue", "B?": "One, Three"])])
        #expect(card.written.isEmpty)
    }

    @Test(arguments: [true, false]) func connectingOffersSoundOnce(_ wanted: Bool) async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let card = try await card()
        #expect(!card.hasChosenSound && !card.playsSound)
        card.review(.claude, connecting: true)
        try await Task.sleep(for: .milliseconds(50))
        card.wantsSound = wanted
        #expect(!card.playsSound, "nothing changes before Connect")
        card.applyChange(offeringSound: true)
        try await Task.sleep(for: .milliseconds(50))
        #expect(card.playsSound == wanted && card.hasChosenSound)
        card.setSound(!wanted)
        card.review(.codex, connecting: true)
        try await Task.sleep(for: .milliseconds(50))
        card.applyChange(offeringSound: true)
        try await Task.sleep(for: .milliseconds(50))
        #expect(card.playsSound == !wanted, "a choice that was made is kept")
    }

    @Test func limitsAreKeptPerAgentAndGoWithTheCard() async throws {
        let card = try await card()
        link.receive?(.limits(.claude, [AgentLimit(minutes: 300, used: 20, resets: nil)]))
        link.receive?(.limits(.codex, [AgentLimit(minutes: 10_080, used: 90, resets: nil)]))
        #expect(card.limits[.claude]?.first?.left == 80 && card.limits[.codex]?.first?.isLow == true)
        #expect(card.limits[.codex]?.first?.window == "week" && card.board.sessions.isEmpty)
        card.stop()
        #expect(card.limits.isEmpty)
    }
}
