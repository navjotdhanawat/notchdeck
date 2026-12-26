import NotchCore
import NotchDesign
import NotchServices
import SwiftUI

struct AgentsPage: View {
    let card: AgentsCard

    var body: some View {
        if let change = card.change {
            ChangeView(card: card, change: change)
        } else if let current = card.current {
            RequestView(card: card, pending: current).id(current.id)
        } else if card.board.sessions.isEmpty {
            ConnectView(card: card)
        } else {
            SessionList(card: card)
        }
    }
}

struct FlashRow: View {
    let flash: AgentsCard.Flash
    var body: some View {
        HStack(spacing: Space.sm) {
            Image(systemName: flash.icon).font(.system(size: 12)).foregroundStyle(Palette.highlight.color)
            Text(flash.name).font(.deckCaptionStrong).foregroundStyle(Palette.ink.color).layoutPriority(1)
            Text(flash.text).font(.deckCaption).foregroundStyle(Palette.inkSoft.color).truncationMode(.tail)
            Spacer(minLength: 0)
        }
        .lineLimit(1)
    }
}

// MARK: Sessions

private struct SessionList: View {
    let card: AgentsCard
    var body: some View {
        VStack(alignment: .leading, spacing: Space.sm) {
            let sessions = card.board.sorted
            if sessions.count < 3 {
                // Few enough to say more about each.
                ForEach(sessions) { SessionRow(card: card, session: $0, lines: sessions.count == 1 ? 3 : 1) }
            } else {
                ScrollView {
                    VStack(spacing: Space.xs) { ForEach(sessions) { SessionRow(card: card, session: $0) } }
                }
                .scrollIndicators(.never)
            }
            ForEach(card.lost, id: \.self) { AgentRow(card: card, agent: $0) }
            if let hint = card.hint { Text(hint).font(.deckCaption).foregroundStyle(Palette.highlight.color) } else { LimitsRow(limits: card.limits) }
        }
    }
}

/// How much is left of each subscription. Nothing at all while no agent has said so.
struct LimitsRow: View {
    let limits: [AgentKind: [AgentLimit]]
    var body: some View {
        // A window that ended says nothing any more. Looked at again each minute, and only while it can be seen.
        TimelineView(.everyMinute) { time in
            let shown = AgentKind.allCases.compactMap { agent in
                let current = (limits[agent] ?? []).filter { $0.resets.map { $0 > time.date } ?? true }
                return current.isEmpty ? nil : (agent: agent, limits: current)
            }
            if !shown.isEmpty {
                HStack(spacing: Space.md) {
                    ForEach(shown, id: \.agent) { agent, all in
                        HStack(spacing: Space.sm) {
                            Text(agent == .claude ? "Claude" : "Codex").foregroundStyle(Palette.inkSoft.color)
                            ForEach(all, id: \.minutes) { LimitMark(agent: agent, limit: $0) }
                        }
                    }
                    Spacer(minLength: 0)
                }
                .font(.deckCaption)
                .lineLimit(1)
                .padding(.horizontal, Space.xs)
                .frame(height: 16)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct LimitMark: View {
    let agent: AgentKind, limit: AgentLimit
    var body: some View {
        HStack(spacing: Space.xs) {
            Text(limit.window).foregroundStyle(Palette.inkSoft.color)
            Capsule().fill(Palette.wellStrong).frame(width: 32, height: 4)
                .overlay(alignment: .leading) { Capsule().fill(color).frame(width: 32 * Double(min(limit.left, 100)) / 100, height: 4) }
            Text("\(limit.left)% left").foregroundStyle(limit.isLow ? Palette.highlight.color : Palette.ink.color)
        }
        .help(words)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(words)
    }
    private var color: Color { limit.isLow ? Palette.highlight.color : Accent.green.color }
    private var words: String {
        let resets = limit.resets.map { ", resets " + $0.formatted(limit.minutes < 1440 ? .dateTime.hour().minute() : .dateTime.weekday(.wide).hour().minute()) }
        return "\(agent.name), \(limit.window): \(limit.left)% left" + (resets ?? "")
    }
}

extension AgentLimit {
    var isLow: Bool { left <= 15 }
    var window: String {
        switch minutes {
        case 10_080: "week"
        case 1440...: "\(minutes / 1440) d"
        case 60...: "\(minutes / 60) h"
        default: "\(minutes) min"
        }
    }
}

private struct StateMark: View {
    let state: AgentSession.State
    var body: some View {
        Image(systemName: state.icon).font(.system(size: 11, weight: .semibold)).foregroundStyle(state.color).frame(width: 16)
            .accessibilityLabel(state.words).help(state.words)
    }
}

private extension AgentSession.State {
    var icon: String {
        switch self { case .working: "ellipsis"; case .waiting: "hand.raised.fill"; case .done: "checkmark"; case .failed: "exclamationmark.triangle.fill"; case .ready: "minus"; case .background: "hourglass" }
    }
    var color: Color {
        switch self { case .working, .background: Accent.green.color; case .waiting: Palette.highlight.color; case .failed: Accent.coral.color; case .done, .ready: Palette.inkSoft.color }
    }
    var words: String {
        switch self { case .working: "Working"; case .waiting: "Waits for you"; case .done: "Done"; case .failed: "Stopped by an error"; case .ready: "Ready"; case .background: "Works in the background" }
    }
}

private struct SessionRow: View {
    let card: AgentsCard
    let session: AgentSession
    /// How much of the task a tall tile shows. `nil` is one low row.
    var lines: Int?
    @State private var hovering = false
    @Environment(\.closeDeck) private var closeDeck

    var body: some View {
        Button { card.open(session); closeDeck() } label: {
            Group { if let lines { tile(lines) } else { row } }
                .background(hovering ? Palette.wellStrong : Palette.well, in: .rect(cornerRadius: lines == nil ? Radius.row : Radius.tile, style: .continuous))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help("Show the window of \(session.name)")
        .accessibilityHint("Shows its window")
    }

    private var note: String { session.note.isEmpty ? session.state.words : session.note }

    @ViewBuilder private var origin: some View {
        Text(session.id.agent == .claude ? "Claude" : "Codex").font(.deckCaption).foregroundStyle(Palette.inkSoft.color)
        // Ticks by itself, and only while it can be seen.
        Text(session.since, style: .relative).font(.deckMono).foregroundStyle(Palette.inkSoft.color).frame(width: 84, alignment: .trailing)
    }

    private func tile(_ lines: Int) -> some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            HStack(spacing: Space.sm) {
                StateMark(state: session.state)
                Text(session.name).font(.deckHeadline).foregroundStyle(Palette.ink.color)
                Spacer(minLength: Space.sm)
                origin
            }
            .lineLimit(1)
            Group {
                if session.task.isEmpty {
                    // Seen for the first time in the middle of its work.
                    Text(note).font(.deckBody).foregroundStyle(Palette.ink.color).lineLimit(lines + 1)
                } else {
                    Text(session.task).font(.deckBody).foregroundStyle(Palette.ink.color).lineLimit(lines)
                    if lines > 1 { Spacer(minLength: 0) }
                    Text(note).font(.deckCaption).foregroundStyle(Palette.inkSoft.color).lineLimit(max(1, lines - 1))
                }
            }
            .multilineTextAlignment(.leading)
            .padding(.leading, 24)
        }
        .padding(.horizontal, Space.md)
        .padding(.vertical, lines > 1 ? Space.md : Space.sm)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var row: some View {
        HStack(spacing: Space.sm) {
            StateMark(state: session.state)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: Space.sm) {
                    Text(session.name).font(.deckTitle).foregroundStyle(Palette.ink.color).layoutPriority(1)
                    if !session.task.isEmpty { Text(session.task).font(.deckBody).foregroundStyle(Palette.inkSoft.color) }
                }
                Text(note).font(.deckCaption).foregroundStyle(Palette.inkSoft.color)
            }
            Spacer(minLength: Space.sm)
            origin
        }
        .lineLimit(1)
        .padding(.horizontal, Space.sm)
        .frame(height: 40)
    }
}

// MARK: A question

private struct RequestView: View {
    let card: AgentsCard
    let pending: AgentBoard.Pending
    @FocusState private var typing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Space.md) {
            HStack(spacing: Space.sm) {
                Image(systemName: "hand.raised.fill").font(.system(size: 13)).foregroundStyle(Palette.highlight.color).accessibilityHidden(true)
                Text(headline).font(.deckHeadline).foregroundStyle(Palette.ink.color).lineLimit(2)
                Spacer(minLength: Space.sm)
                Text(pending.isFromHelper ? "\(pending.request.agent.name), a helper" : pending.request.agent.name)
                    .font(.deckCaption).foregroundStyle(Palette.inkSoft.color).fixedSize()
                if card.board.pending.count > 1 {
                    Text("+\(card.board.pending.count - 1) more").font(.deckCaptionStrong).foregroundStyle(Palette.highlight.color).fixedSize()
                }
            }
            content
            buttons
        }
    }

    private var headline: String {
        let name = card.name(of: pending)
        return switch pending.request.content {
        case .tool:
            switch pending.request.tool.name {
            case "Bash": "\(name) wants to run a command"
            case "Edit", "MultiEdit", "Write", "NotebookEdit", "apply_patch": "\(name) wants to change files"
            case "WebFetch": "\(name) wants to read a web page"
            default: "\(name) wants to use \(pending.request.tool.name.replacing("mcp__", with: "").replacing("__", with: ": "))"
            }
        case .questions(let questions): questions[min(card.questionIndex, questions.count - 1)].text
        case .plan: "\(name) has a plan"
        }
    }

    @ViewBuilder private var content: some View {
        switch pending.request.content {
        case .tool(let lines, let always):
            LinesView(lines: lines)
            // Said in full, because it lasts longer than this one answer.
            if let always {
                Text("Always Allow covers \(always)").font(.deckCaption).foregroundStyle(Palette.inkSoft.color).lineLimit(2).textSelection(.enabled)
            }
        case .plan(let plan):
            ScrollView {
                Text(Self.formatted(plan))
                    .font(.deckBody).foregroundStyle(Palette.ink.color)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(Space.md)
            }
            .well()
        case .questions(let questions): options(questions[min(card.questionIndex, questions.count - 1)])
        }
    }

    /// Bold, code and headings. Everything else stays as written.
    static func formatted(_ plan: String) -> AttributedString {
        var all = AttributedString()
        for (index, line) in plan.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
            let heading = line.prefixMatch(of: /#{1,6} +/)
            let text = String(heading.map { line[$0.range.upperBound...] } ?? line)
            var part = (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(text)
            if heading != nil { part.font = .deckTitle }
            // A link's address could differ from its words, and nothing here should open on a click.
            part.link = nil
            all += (index > 0 ? AttributedString("\n") : AttributedString()) + part
        }
        return all
    }

    private func options(_ question: AgentQuestion) -> some View {
        let written = card.written[card.questionIndex], ownKey = question.options.count + 1
        return ScrollView {
            VStack(spacing: Space.xs) {
                ForEach(Array(question.options.enumerated()), id: \.offset) { index, option in
                    let picked = card.picks[card.questionIndex]?.contains(index) == true
                    Button { card.pick(index, in: pending.id) } label: {
                        HStack(spacing: Space.sm) {
                            KeyMark("\(index + 1)", strong: picked)
                            Text(option.label).font(.deckTitle).foregroundStyle(Palette.ink.color).layoutPriority(1)
                            Text(option.detail).font(.deckCaption).foregroundStyle(Palette.inkSoft.color).lineLimit(1)
                            Spacer(minLength: 0)
                            if picked { Image(systemName: "checkmark").font(.deckCaptionStrong).foregroundStyle(Palette.highlight.color) }
                        }
                        .padding(.horizontal, Space.sm)
                        .frame(height: 32)
                        .background(picked ? Palette.wellStrong : Palette.well, in: .rect(cornerRadius: Radius.row, style: .continuous))
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .keys(index < 9 && !card.isWritingFeedback ? "\(index + 1)" : nil)
                    .help(option.detail.isEmpty ? option.label : option.detail)
                    .accessibilityAddTraits(picked ? .isSelected : [])
                }
                // Agents leave this choice out of the list and expect it to be there.
                Button { card.write(in: pending.id) } label: {
                    HStack(spacing: Space.sm) {
                        KeyMark("\(ownKey)", strong: written != nil)
                        Text(written ?? "Something else…").font(.deckTitle).foregroundStyle((written == nil ? Palette.inkSoft : Palette.ink).color).lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, Space.sm)
                    .frame(height: 32)
                    .background(written != nil ? Palette.wellStrong : Palette.well, in: .rect(cornerRadius: Radius.row, style: .continuous))
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .keys(ownKey < 10 && !card.isWritingFeedback ? "\(ownKey)" : nil)
                .help("Answer in your own words")
                .accessibilityAddTraits(written != nil ? .isSelected : [])
            }
        }
        .scrollIndicators(.never)
        .frame(maxHeight: .infinity)
    }

    @ViewBuilder private var buttons: some View {
        let id = pending.id
        HStack(spacing: Space.sm) {
            if card.isWritingFeedback {
                TextField(prompt, text: Binding { card.feedback } set: { card.feedback = $0 },
                          prompt: Text(prompt).foregroundStyle(Palette.inkSoft.color))
                    .textFieldStyle(.plain).font(.deckBody).foregroundStyle(Palette.ink.color)
                    .focused($typing).onAppear { typing = true }
                    .onSubmit { send(id) }
                    .padding(.horizontal, Space.sm).frame(height: 24)
                    .background(Palette.well, in: .capsule)
                Button("Cancel") { card.isWritingFeedback = false }.buttonStyle(PillButtonStyle(prominent: false))
                Button(isQuestion ? "Answer" : "Send") { send(id) }.buttonStyle(PillButtonStyle())
            } else {
                Button("Answer in Its Window") { card.answer(id, .leave) }.buttonStyle(PillButtonStyle(prominent: false))
                    .help("Leave this to \(pending.request.agent.name) and show its window")
                Spacer(minLength: Space.sm)
                switch pending.request.content {
                case .tool(_, let always):
                    choice("Deny", "3", prominent: false) { card.answer(id, .deny("The owner said no in NotchDeck.")) }
                    if let always {
                        choice("Always Allow", "2", prominent: false) { card.answer(id, .allowAlways) }.help("Allows \(always)").accessibilityHint("Allows \(always)")
                    }
                    choice("Allow", "1") { card.answer(id, .allow) }
                case .plan:
                    choice("Change…", "2", prominent: false) { card.isWritingFeedback = true }
                    choice("Approve", "1") { card.answer(id, .allow) }
                case .questions(let questions):
                    if questions.count > 1 {
                        Text("\(card.questionIndex + 1) of \(questions.count)").font(.deckMono).foregroundStyle(Palette.inkSoft.color)
                    }
                    if questions[min(card.questionIndex, questions.count - 1)].allowsSeveral {
                        Button(card.questionIndex + 1 < questions.count ? "Next" : "Send") { card.nextQuestion(id) }
                            .buttonStyle(PillButtonStyle()).disabled(!card.isAnswered)
                    }
                }
            }
        }
        .frame(height: 24)
    }

    private var isQuestion: Bool { if case .questions = pending.request.content { true } else { false } }
    private var prompt: String { isQuestion ? "Your answer" : "What should change?" }
    private func send(_ id: AgentRequest.ID) { if isQuestion { card.sendWritten(id) } else { card.sendFeedback(id) } }

    private func choice(_ title: String, _ key: String, prominent: Bool = true, action: @escaping () -> Void) -> some View {
        Button(action: action) { HStack(spacing: 6) { Text(title); Text(key).opacity(0.6).accessibilityHidden(true) } }
            .buttonStyle(PillButtonStyle(prominent: prominent)).keys(key)
    }
}

private extension View {
    /// A bare key, which only arrives after a click on the deck or its shortcut.
    @ViewBuilder func keys(_ key: String?) -> some View {
        if let key, let character = key.first { keyboardShortcut(KeyEquivalent(character), modifiers: []) } else { self }
    }
}

private struct KeyMark: View {
    let key: String, strong: Bool
    init(_ key: String, strong: Bool) { self.key = key; self.strong = strong }
    var body: some View {
        Text(key).font(.deckMono).foregroundStyle((strong ? Palette.inkOnAccent : Palette.inkSoft).color)
            .frame(width: 18, height: 18)
            .background(strong ? Palette.highlight.color : Palette.wellStrong, in: .rect(cornerRadius: 5, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// Code or a file change. It scrolls, and says how much there is.
struct LinesView: View {
    let lines: [DetailLine]
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 2) {
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                    let (mark, color): (String, Color) = switch line.kind {
                    case .plain: ("", Palette.ink.color)
                    case .added: ("+ ", Accent.green.color)
                    case .removed: ("− ", Accent.coral.color)
                    }
                    Text(mark + line.text).foregroundStyle(color).fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .font(.deckMono)
            .padding(Space.md)
        }
        .overlay(alignment: .bottomTrailing) {
            if lines.count > 6 {
                Text("\(lines.count) lines").font(.deckCaption).foregroundStyle(Palette.ink.color)
                    .padding(.horizontal, Space.sm).frame(height: 20).background(.black.opacity(0.8), in: .capsule).padding(Space.sm)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .well()
    }
}

// MARK: Connecting

private struct ConnectView: View {
    let card: AgentsCard
    var body: some View {
        VStack(alignment: .leading, spacing: Space.md) {
            HStack(spacing: Space.md) {
                Image(systemName: card.icon).font(.system(size: 18)).foregroundStyle(card.accent)
                    .frame(width: 40, height: 40).background(card.accent.opacity(0.14), in: .circle).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(card.isAnyConnected ? "No agents running" : "See your coding agents here").font(.deckHeadline).foregroundStyle(Palette.ink.color)
                    Text(card.isAnyConnected ? "Start one in any terminal and it shows up. One that already runs appears with its next step."
                         : "Connect one to follow its work and answer it from the notch. You see every change first.")
                        .font(.deckBody).foregroundStyle(Palette.inkSoft.color).fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }
            ForEach(AgentKind.allCases, id: \.self) { AgentRow(card: card, agent: $0) }
            Spacer(minLength: 0)
            if let note = card.problem ?? card.hint { Text(note).font(.deckCaption).foregroundStyle(Palette.highlight.color).lineLimit(2) }
        }
    }
}

private struct AgentRow: View {
    let card: AgentsCard
    let agent: AgentKind
    var body: some View {
        HStack(spacing: Space.sm) {
            Text(agent.name).font(.deckTitle).foregroundStyle(Palette.ink.color)
            Text(detail).font(.deckCaption).foregroundStyle(Palette.inkSoft.color).lineLimit(1).help(detail)
            Spacer(minLength: Space.sm)
            switch card.connections[agent] {
            case .notConnected?: Button("Connect…") { card.review(agent, connecting: true) }.buttonStyle(PillButtonStyle())
            case .outdated?: Button("Update…") { card.review(agent, connecting: true) }.buttonStyle(PillButtonStyle())
            case .lost?: Button("Reconnect…") { card.review(agent, connecting: true) }.buttonStyle(PillButtonStyle())
            case .connected?, .connectedWithoutLimits?: Image(systemName: "checkmark").font(.deckCaptionStrong).foregroundStyle(card.accent).accessibilityHidden(true)
            default: EmptyView()
            }
        }
        .padding(.horizontal, Space.md)
        .frame(height: 36)
        .well(radius: Radius.row)
    }
    private var detail: String { AgentsSettings.detail(card.connections[agent]) }
}

/// The exact lines, before anything is written.
private struct ChangeView: View {
    let card: AgentsCard
    let change: HookChange
    var body: some View {
        VStack(alignment: .leading, spacing: Space.md) {
            VStack(alignment: .leading, spacing: 2) {
                Text(change.isConnecting ? "Connect \(change.agent.name)" : "Disconnect \(change.agent.name)").font(.deckHeadline).foregroundStyle(Palette.ink.color)
                Text(explanation).font(.deckCaption).foregroundStyle(Palette.inkSoft.color).fixedSize(horizontal: false, vertical: true)
            }
            LinesView(lines: change.lines)
            HStack(spacing: Space.sm) {
                if change.isConnecting, !card.hasChosenSound, card.problem == nil {
                    Toggle("Play a sound when an agent finishes or needs you", isOn: Binding { card.wantsSound } set: { card.wantsSound = $0 })
                        .toggleStyle(.switch).controlSize(.mini).tint(card.accent)
                        .font(.deckCaption).foregroundStyle(Palette.ink.color)
                }
                if let problem = card.problem { Text(problem).font(.deckCaption).foregroundStyle(Palette.highlight.color).lineLimit(1).help(problem) }
                Spacer(minLength: Space.sm)
                Button("Cancel") { card.cancelChange() }.buttonStyle(PillButtonStyle(prominent: false))
                Button(change.isConnecting ? "Connect" : "Disconnect") { card.applyChange(offeringSound: change.isConnecting) }.buttonStyle(PillButtonStyle()).disabled(card.isApplying)
            }
            .frame(height: 24)
        }
    }
    private var explanation: String {
        let file = (change.file.path as NSString).abbreviatingWithTildeInPath
        return "These lines change in \(file). A copy of the file is kept first."
            + (change.removesOldNotchDeck ? " Hooks of the old NotchDeck are removed." : "")
    }
}

// MARK: Home and Settings

struct AgentsWidget: View {
    let card: AgentsCard

    var body: some View {
        let sessions = card.board.sorted
        if sessions.count == 1 {
            WidgetMessage(icon: state(sessions[0]) == .working ? card.icon : state(sessions[0]).icon, title: sessions[0].name, accent: state(sessions[0]).color) { Text(note(sessions[0])) }
                .accessibilityElement(children: .combine)
                .accessibilityValue(state(sessions[0]).words)
        } else {
            VStack(alignment: .leading, spacing: Space.xs) { ForEach(sessions.prefix(3)) { row($0) } }
                .frame(maxHeight: .infinity)
        }
    }

    private func state(_ session: AgentSession) -> AgentSession.State {
        card.board.pending.contains { $0.session == session.id } ? .waiting : session.state
    }
    private func note(_ session: AgentSession) -> String { session.note.isEmpty ? state(session).words : session.note }

    private func row(_ session: AgentSession) -> some View {
        HStack(spacing: Space.xs) {
            StateMark(state: state(session))
            VStack(alignment: .leading, spacing: 0) {
                Text(session.name).font(.deckTitle).foregroundStyle(Palette.ink.color)
                Text(note(session)).font(.deckCaption).foregroundStyle(Palette.inkSoft.color)
            }
            Spacer(minLength: 0)
        }
        .lineLimit(1)
        .padding(.horizontal, Space.xs)
        .frame(height: 40)
        .well(radius: Radius.row)
        .accessibilityElement(children: .combine)
    }
}

struct AgentsSettings: View {
    let card: AgentsCard
    /// The change was asked for here and not on the deck, which shows it itself.
    @State private var asked = false

    var body: some View {
        Section {
            Toggle(isOn: Binding { card.playsSound } set: { card.setSound($0) }) {
                Text("Play a sound")
                Text("When an agent finishes or needs you")
            }
        }
        Section {
            ForEach(AgentKind.allCases, id: \.self) { agent in
                LabeledContent {
                    switch card.connections[agent] {
                    case .notConnected?: Button("Connect…") { review(agent, connecting: true) }
                    case .outdated?: Button("Update…") { review(agent, connecting: true) }
                    case .lost?: Button("Reconnect…") { review(agent, connecting: true) }
                    case .connected?, .connectedWithoutLimits?: Button("Disconnect…") { review(agent, connecting: false) }
                    default: EmptyView()
                    }
                } label: {
                    Text(agent.name)
                    status(card.connections[agent])
                }
            }
            if [.connected, .connectedWithoutLimits].contains(card.connections[.claude]) {
                let isOn = card.connections[.claude] == .connected
                Toggle(isOn: Binding { isOn } set: { review(.claude, connecting: true, limits: $0) }) {
                    Text("Show how much of your Claude plan is left")
                    Text("Changes Claude Code’s status line. You see the lines first")
                }
            }
        } header: { Text("Connections") } footer: {
            if let note = card.problem ?? card.hint { Text(note).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading) }
        }
        .sheet(isPresented: Binding { asked && card.change != nil } set: { if !$0 { cancel() } }) {
            if let change = card.change { ChangeSheet(card: card, change: change, cancel: cancel) }
        }
        .onChange(of: card.change == nil) { if card.change == nil { asked = false } }
    }

    private func review(_ agent: AgentKind, connecting: Bool, limits: Bool? = nil) {
        asked = true
        card.review(agent, connecting: connecting, limits: limits)
    }
    private func cancel() {
        asked = false
        card.cancelChange()
    }

    @ViewBuilder private func status(_ connection: AgentConnection?) -> some View {
        switch connection {
        case .connected?, .connectedWithoutLimits?:
            HStack(spacing: Space.xs) {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).accessibilityHidden(true)
                Text(Self.detail(connection))
            }
        case .lost?, .outdated?, .blocked?:
            HStack(spacing: Space.xs) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Palette.caution).accessibilityHidden(true)
                Text(Self.detail(connection))
            }
        default: Text(Self.detail(connection))
        }
    }

    static func detail(_ connection: AgentConnection?) -> String {
        switch connection {
        case nil: "Checking"
        case .notInstalled?: "Not on this Mac"
        case .notConnected?: "Not connected"
        case .connected?, .connectedWithoutLimits?: "Connected"
        case .outdated?: "Connected by another version"
        case .lost?: "NotchDeck was moved, so nothing arrives"
        case .blocked(let reason)?: reason
        }
    }
}

/// The exact lines, before anything is written.
private struct ChangeSheet: View {
    let card: AgentsCard
    let change: HookChange
    let cancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Space.md) {
            Text("\(change.isConnecting ? "Connect" : "Disconnect") \(change.agent.name)").font(.headline)
            Text("These lines change in \((change.file.path as NSString).abbreviatingWithTildeInPath). A copy of the file is kept.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            LinesView(lines: change.lines).frame(height: 180).background(Palette.deck.color, in: .rect(cornerRadius: Radius.tile))
            if let problem = card.problem { Label(problem, systemImage: "exclamationmark.triangle.fill").foregroundStyle(Palette.caution) }
            HStack {
                Spacer()
                Button("Cancel", action: cancel).keyboardShortcut(.cancelAction)
                Button(change.isConnecting ? "Connect" : "Disconnect") { card.applyChange() }.keyboardShortcut(.defaultAction).disabled(card.isApplying)
            }
        }
        .padding(Space.xl)
        .frame(width: 480)
    }
}
