import Foundation
import NotchServices

/// One running agent, as the deck shows it.
nonisolated struct AgentSession: Identifiable, Equatable, Sendable {
    enum State: Equatable, Sendable {
        case working, waiting, done, failed, ready
        /// The turn is over, but something it started still runs.
        case background
    }
    struct ID: Hashable, Sendable { let agent: AgentKind, session: String }

    let id: ID
    var folder: String
    var place: SessionPlace
    var process: pid_t?
    var state = State.ready
    /// What the owner asked for last.
    var task = ""
    /// What it does or said last.
    var note = ""
    /// Whether the owner started this turn. Otherwise background work did.
    var isOwnersTurn = true
    /// Since when it has been in this state.
    var since: Date
    var name: String { folder.isEmpty ? id.agent.name : (folder as NSString).lastPathComponent }
}

/// Every session and open question, worked out from messages. No system calls.
nonisolated struct AgentBoard: Equatable, Sendable {
    enum News: Equatable, Sendable { case asks(AgentRequest), needsInput(AgentSession), finished(AgentSession), failed(AgentSession) }
    struct Pending: Identifiable, Equatable, Sendable {
        let request: AgentRequest
        let session: AgentSession.ID
        let isFromHelper: Bool
        let since: Date
        var id: UUID { request.id }
    }

    private(set) var sessions: [AgentSession] = []
    /// Oldest first. The first one is on the page.
    private(set) var pending: [Pending] = []

    func session(_ id: AgentSession.ID) -> AgentSession? { sessions.first { $0.id == id } }
    var working: Int { sessions.count { $0.state == .working } }
    var inBackground: Int { sessions.count { $0.state == .background } }

    /// What needs the owner first, then what works, then the rest. The newest first in each.
    var sorted: [AgentSession] {
        func rank(_ session: AgentSession) -> Int {
            if pending.contains(where: { $0.session == session.id }) || session.state == .waiting { return 0 }
            return session.state == .working ? 1 : session.state == .background ? 2 : 3
        }
        return sessions.sorted { (rank($0), $1.since) < (rank($1), $0.since) }
    }

    /// - Returns: what the owner may want to hear about.
    mutating func apply(_ message: AgentMessage, at now: Date) -> News? {
        let id = AgentSession.ID(agent: message.agent, session: message.session)
        if message.event == .ended {
            remove(id)
            return nil
        }
        // Agents on the same Mac, so an old one without a sign of life is only forgotten after a day.
        sessions.removeAll { now.timeIntervalSince($0.since) > 86_400 && $0.state != .working && $0.id != id }
        if session(id) == nil {
            // One window that began a new conversation, for example with /clear, is still one row.
            if let process = message.process, message.event == .started { forget(process) }
            sessions.append(AgentSession(id: id, folder: message.folder, place: message.place, process: message.process, since: now))
        }
        guard let index = sessions.firstIndex(where: { $0.id == id }) else { return nil }
        var session = sessions[index]
        session.place = message.place
        session.process = message.process ?? session.process
        if session.folder.isEmpty { session.folder = message.folder }
        func turn(_ state: AgentSession.State) { if session.state != state { session.state = state; session.since = now } }

        var news: News?
        switch message.event {
        case .started: break
        case .prompted(let prompt):
            settle(id)
            session.task = Self.line(prompt)
            session.note = ""
            session.isOwnersTurn = true
            session.state = .working
            session.since = now
        case .woken(let reason):
            // The owner's task stays, and so does a helper's open question.
            if session.state != .working { session.isOwnersTurn = false }
            turn(.working)
            session.note = Self.line(reason)
        case .willUse(let tool):
            // A helper in the background does not start the agent's own turn again.
            if !(message.isFromHelper && session.state == .background) { turn(.working) }
            session.note = tool.activity
        case .didUse(let tool):
            // Answered in the agent's own window. Its hook does not hear about that, but the tool ran.
            pending.removeAll { $0.session == id && $0.request.tool.isSameCall(as: tool) }
            if session.state == .waiting { turn(.working) }
        case .asks(let request):
            if !(message.isFromHelper && session.state == .background) { turn(.working) }
            pending.append(Pending(request: request, session: id, isFromHelper: message.isFromHelper, since: now))
            news = .asks(request)
        case .needsInput(let text):
            turn(.waiting)
            session.note = Self.line(text)
            news = .needsInput(session)
        case .finished(let text, let running):
            // A helper that stops says so with another event. This is the agent itself.
            if let first = running.first {
                pending.removeAll { $0.session == id && !$0.isFromHelper }
                turn(.background)
                session.note = "Still running: " + Self.line(first) + (running.count > 1 ? " and \(running.count - 1) more" : "")
                // Going from one background task to the next is no news.
                if session.isOwnersTurn { news = .finished(session) }
            } else {
                settle(id)
                turn(.done)
                session.note = Self.line(text)
                news = .finished(session)
            }
        case .failed(let text):
            settle(id)
            turn(.failed)
            session.note = text.isEmpty ? "Stopped by an error" : Self.line(text)
            news = .failed(session)
        case .interrupted:
            settle(id)
            turn(.ready)
            session.note = "Stopped by you"
        case .ended: break
        }
        sessions[index] = session
        return news
    }

    /// The owner decided, or nobody waits any more.
    mutating func settle(request id: AgentRequest.ID, waitsInWindow: Bool = false, at now: Date) {
        guard let index = pending.firstIndex(where: { $0.id == id }) else { return }
        let session = pending.remove(at: index).session
        guard waitsInWindow, let place = sessions.firstIndex(where: { $0.id == session }) else { return }
        sessions[place].state = .waiting
        sessions[place].since = now
        sessions[place].note = "Waits in its window"
    }

    mutating func forget(_ process: pid_t) { sessions.filter { $0.process == process }.map(\.id).forEach { remove($0) } }

    private mutating func remove(_ id: AgentSession.ID) {
        settle(id)
        sessions.removeAll { $0.id == id }
    }
    private mutating func settle(_ id: AgentSession.ID) { pending.removeAll { $0.session == id } }

    /// The first line with words in it, without Markdown marks.
    static func line(_ text: String) -> String {
        let first = text.split(whereSeparator: \.isNewline).lazy
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "#*->` \t")) }.first { !$0.isEmpty } ?? ""
        return String(first.prefix(200)).replacing("**", with: "").replacing("`", with: "")
    }
}
