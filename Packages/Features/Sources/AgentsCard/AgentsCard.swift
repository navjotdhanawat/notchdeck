import AppKit
import NotchCore
import NotchDesign
import NotchServices
import SwiftUI

/// Every coding agent on this Mac: what it does, what it asks, and a way to its window.
@Observable
public final class AgentsCard: NotchCard {
    public let id: CardID = "agents"
    public let title = "Agents"
    public let summary = "Shows your coding agents and lets you answer them."
    public let icon = "terminal.fill"
    public let accent = Accent.green.color
    /// Control-Option-A
    public let shortcut: CardShortcut? = CardShortcut(keyCode: 0, label: "⌃⌥A")
    /// On Home only while an agent runs.
    public var widgetWidth: WidgetWidth? { board.sessions.isEmpty ? nil : .fixed(208) }
    public var pageSize: CGSize { CGSize(width: 640, height: change != nil || current != nil ? 280 : 216) }
    public var badge: Int { board.pending.count }
    public var live: LiveInfo? {
        if let flash { return LiveInfo(style: .below, urgency: 90, label: flash.label, opensPage: current != nil || !lost.isEmpty) }
        if let current { return LiveInfo(urgency: 80, label: "\(name(of: current)) asks for you", opensPage: true) }
        // Quieter than a song's countdown to a meeting, louder than the song.
        if board.working > 0 { return LiveInfo(urgency: 20, label: board.working == 1 ? "1 agent working" : "\(board.working) agents working") }
        return board.inBackground > 0 ? LiveInfo(urgency: 15, label: "\(board.inBackground) \(board.inBackground == 1 ? "agent has" : "agents have") work in the background") : nil
    }

    struct Flash: Equatable { let icon: String, name: String, text: String; var label: String { "\(name): \(text)" } }

    private(set) var board = AgentBoard()
    /// The row under the notch for something that just happened.
    private(set) var flash: Flash?
    private(set) var connections: [AgentKind: AgentConnection] = [:]
    /// What each agent said last about its subscription.
    private(set) var limits: [AgentKind: [AgentLimit]] = [:]
    /// A change to an agent's settings that waits for the owner's yes.
    private(set) var change: HookChange?
    private(set) var isApplying = false
    private(set) var problem: String?
    private(set) var hint: String?
    private(set) var playsSound = false
    /// Whether the owner has said yes or no to sounds. Until then, connecting an agent offers them.
    private(set) var hasChosenSound = false
    /// The switch shown while connecting. It counts only once the owner presses Connect.
    var wantsSound = true
    /// Options picked so far, by question.
    private(set) var picks: [Int: Set<Int>] = [:]
    private(set) var questionIndex = 0
    /// What the owner writes: how a plan should change, or an answer that is not among the options.
    var feedback = ""
    var isWritingFeedback = false
    /// Written answers, by question.
    private(set) var written: [Int: String] = [:]

    private nonisolated struct Saved: Codable, Sendable { var playsSound: Bool }
    private let store: VersionedStore<Saved>
    private let link: any AgentLink
    private let hooks: any AgentConnecting
    private let opener: any SessionOpening
    private let playSound: (Bool) -> Void
    private let now: () -> Date
    private let showFor: Duration
    @ObservationIgnored private var flashing: Task<Void, Never>?
    @ObservationIgnored private var checking: Task<Void, Never>?
    /// When the request on the page came forward.
    @ObservationIgnored private var shownSince = Date.distantPast
    @ObservationIgnored private var isRunning = false

    public init(storage: URL, link: any AgentLink, hooks: any AgentConnecting, opener: any SessionOpening,
                playSound: @escaping (_ needsYou: Bool) -> Void = { NSSound(named: $0 ? "Ping" : "Glass")?.play() },
                now: @escaping () -> Date = { .now }, showFor: Duration = .seconds(5)) {
        store = VersionedStore(name: "agents", in: storage, version: 1)
        self.link = link
        self.hooks = hooks
        self.opener = opener
        self.playSound = playSound
        self.now = now
        self.showFor = showFor
    }

    // MARK: Lifecycle

    public func start() async throws {
        let store = store
        let saved = try await Task.detached { try store.load() }.value
        try Task.checkCancellation()
        playsSound = saved.value?.playsSound ?? false
        hasChosenSound = saved.value != nil
        isRunning = true
        try await link.start { [weak self] in self?.receive($0) }
        await check()
        // Its hooks fail without a word, so the agent would just never show up.
        if isRunning, flash == nil, let agent = lost.first {
            show(Flash(icon: "exclamationmark.triangle.fill", name: agent.name, text: "Has to be connected again"))
        }
    }

    public func stop() {
        isRunning = false
        link.stop()
        flashing?.cancel()
        checking?.cancel()
        board = AgentBoard()
        flash = nil
        connections = [:]
        limits = [:]
        change = nil
        isApplying = false
        resetAnswer()
        deckClosed()
    }

    public func pageAppeared(byShortcut: Bool) {
        flash = nil
        checking?.cancel()
        checking = Task { [weak self] in await self?.check() }
    }

    public func deckClosed() {
        problem = nil
        hint = nil
        if !isApplying { change = nil }
        isWritingFeedback = false
    }

    // MARK: Messages

    private func receive(_ signal: AgentSignal) {
        guard isRunning else { return }
        let before = current?.id
        switch signal {
        case .message(let message):
            if let news = board.apply(message, at: now()) { tell(news, isFromHelper: message.isFromHelper) }
        case .withdrawn(let request): board.settle(request: request, at: now())
        case .processEnded(let process): board.forget(process)
        case .limits(let agent, let all): if limits[agent] != all { limits[agent] = all }
        }
        if current?.id != before { resetAnswer() }
    }

    private func tell(_ news: AgentBoard.News, isFromHelper: Bool) {
        let flash: Flash
        var needsYou = true
        switch news {
        case .asks(let request):
            guard let pending = board.pending.last(where: { $0.id == request.id }) else { return }
            let text = switch request.content {
            case .tool: request.tool.activity
            case .questions(let questions): questions[0].text
            case .plan: "Has a plan for you"
            }
            flash = Flash(icon: "hand.raised.fill", name: name(of: pending), text: text)
        case .needsInput(let session): flash = Flash(icon: "hand.raised.fill", name: session.name, text: session.note.isEmpty ? "Needs you" : session.note)
        case .finished(let session) where session.state == .background:
            flash = Flash(icon: "hourglass", name: session.name, text: session.note); needsYou = false
        case .finished(let session): flash = Flash(icon: "checkmark.circle.fill", name: session.name, text: "Done"); needsYou = false
        case .failed(let session): flash = Flash(icon: "exclamationmark.triangle.fill", name: session.name, text: "Stopped by an error")
        }
        if playsSound { playSound(needsYou) }
        show(flash)
    }

    private func show(_ flash: Flash) {
        flashing?.cancel()
        self.flash = flash
        flashing = Task { [weak self, showFor] in
            try? await Task.sleep(for: showFor)
            if !Task.isCancelled { self?.flash = nil }
        }
    }

    // MARK: Answering

    var current: AgentBoard.Pending? { board.pending.first }
    func name(of pending: AgentBoard.Pending) -> String { board.session(pending.session)?.name ?? pending.request.agent.name }

    private func resetAnswer() {
        picks = [:]
        written = [:]
        questionIndex = 0
        feedback = ""
        isWritingFeedback = false
        shownSince = now()
    }

    /// - Parameter id: what the button belonged to. A press that was meant for the request before does nothing.
    func answer(_ id: AgentRequest.ID, _ decision: AgentDecision) {
        guard let current, current.id == id, now().timeIntervalSince(shownSince) >= 0.4 else { return }
        link.answer(current.request, decision)
        board.settle(request: id, waitsInWindow: decision == .leave, at: now())
        flash = nil
        resetAnswer()
        if decision == .leave, let session = board.session(current.session) { open(session) }
    }

    func pick(_ option: Int, in id: AgentRequest.ID) {
        guard let current, current.id == id, case .questions(let questions) = current.request.content,
              questions.indices.contains(questionIndex), questions[questionIndex].options.indices.contains(option),
              now().timeIntervalSince(shownSince) >= 0.4 else { return }
        if questions[questionIndex].allowsSeveral {
            picks[questionIndex, default: []].formSymmetricDifference([option])
        } else {
            picks[questionIndex] = [option]
            written[questionIndex] = nil
            nextQuestion(id)
        }
    }

    /// Opens the field for an answer of one's own.
    func write(in id: AgentRequest.ID) {
        guard let current, current.id == id, now().timeIntervalSince(shownSince) >= 0.4 else { return }
        feedback = written[questionIndex] ?? ""
        isWritingFeedback = true
    }

    /// An answer in the owner's words. With several allowed it joins what is picked, otherwise it is the answer.
    func sendWritten(_ id: AgentRequest.ID) {
        guard let current, current.id == id, case .questions(let questions) = current.request.content else { return }
        let text = feedback.trimmingCharacters(in: .whitespacesAndNewlines)
        isWritingFeedback = false
        feedback = ""
        written[questionIndex] = text.isEmpty ? nil : text
        guard !text.isEmpty, !questions[questionIndex].allowsSeveral else { return }
        picks[questionIndex] = nil
        nextQuestion(id)
    }

    /// Whether the question on the page has an answer.
    var isAnswered: Bool { picks[questionIndex]?.isEmpty == false || written[questionIndex] != nil }

    /// The next question, or all answers once there is none left.
    func nextQuestion(_ id: AgentRequest.ID) {
        guard let current, current.id == id, case .questions(let questions) = current.request.content, isAnswered else { return }
        if questionIndex + 1 < questions.count {
            questionIndex += 1
            shownSince = now()
            return
        }
        var answers: [String: String] = [:]
        for (index, question) in questions.enumerated() {
            let picked = (picks[index] ?? []).sorted().map { question.options[$0].label }
            answers[question.text] = (picked + [written[index]].compactMap(\.self)).joined(separator: ", ")
        }
        answer(id, .answers(answers))
    }

    func sendFeedback(_ id: AgentRequest.ID) {
        let text = feedback.trimmingCharacters(in: .whitespacesAndNewlines)
        answer(id, .deny(text.isEmpty ? "Not yet. Please keep planning." : text))
    }

    func open(_ session: AgentSession) {
        hint = nil
        Task { [weak self, opener] in
            if await !opener.open(session.place) { self?.hint = "Unable to find the window of \(session.name)" }
        }
    }

    // MARK: Connecting

    var isAnyConnected: Bool { connections.values.contains { [.connected, .connectedWithoutLimits, .outdated].contains($0) } }

    /// Agents that were connected and can no longer report.
    var lost: [AgentKind] { AgentKind.allCases.filter { connections[$0] == .lost } }

    private func check() async {
        for agent in AgentKind.allCases {
            let found = await hooks.connection(to: agent)
            guard isRunning, !Task.isCancelled else { return }
            if connections[agent] != found { connections[agent] = found }
        }
    }

    /// Works out the change and shows it. Nothing is written yet.
    func review(_ agent: AgentKind, connecting: Bool, limits: Bool? = nil) {
        problem = nil
        Task { [weak self, hooks] in
            do { self?.change = try await hooks.change(for: agent, connecting: connecting, limits: limits) } catch { self?.problem = error.localizedDescription }
        }
    }

    func cancelChange() { change = nil; problem = nil }

    /// - Parameter offeringSound: the switch for sounds was shown with the change.
    func applyChange(offeringSound: Bool = false) {
        guard let change, !isApplying else { return }
        isApplying = true
        problem = nil
        Task { [weak self, hooks] in
            do {
                try await hooks.apply(change)
                self?.change = nil
                if offeringSound, let self, !self.hasChosenSound { self.setSound(self.wantsSound) }
                if change.agent == .codex, change.isConnecting { self?.hint = "In Codex, open /hooks once and trust the new hooks." }
            } catch { self?.problem = error.localizedDescription }
            self?.isApplying = false
            await self?.check()
        }
    }

    func setSound(_ on: Bool) {
        playsSound = on
        hasChosenSound = true
        do { try store.save(Saved(playsSound: on)) } catch { problem = "Unable to save the setting" }
    }

    // MARK: Views

    @ViewBuilder public func expanded(_ placement: CardPlacement) -> some View {
        switch placement {
        case .page: AgentsPage(card: self)
        case .widget: AgentsWidget(card: self)
        }
    }
    @ViewBuilder public func compact(_ slot: CompactSlot) -> some View {
        switch slot {
        case .leading:
            Image(systemName: current != nil ? "hand.raised.fill" : board.working > 0 ? icon : "hourglass").font(.system(size: 12, weight: .medium))
                .foregroundStyle(current == nil ? accent : Palette.highlight.color)
        case .trailing:
            Text("\(current != nil ? board.pending.count : board.working > 0 ? board.working : board.inBackground)").font(.deckMono)
                .foregroundStyle(current == nil ? accent : Palette.highlight.color)
        case .below: if let flash { FlashRow(flash: flash) }
        }
    }
    public func settings() -> some View { AgentsSettings(card: self) }
}
