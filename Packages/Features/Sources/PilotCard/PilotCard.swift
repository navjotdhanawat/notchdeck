// A mock of an agent that works on this Mac by voice. Release builds leave it out.
#if DEBUG
import Foundation
import NotchCore
import NotchDesign
import NotchServices
import SwiftUI

nonisolated struct PilotSettings: Codable, Equatable, Sendable {
    /// `nil` is no light.
    var effect: LightEffect? = .aurora
    var showsPet = true
}

@Observable
public final class PilotCard: AddonCard {
    enum Stage: Equatable {
        case idle, listening, thinking, working
        case asking(PilotQuestion)
        case finished(String)
    }

    public let id: CardID = "pilot"
    public let title = "Pilot"
    public let summary = "Does things on this Mac when you ask by voice. A demo for now."
    public let icon = "waveform.circle.fill"
    public let accent = Accent.rose.color
    public let shortcut: CardShortcut? = CardShortcut(keyCode: 35, label: "⌃⌥P")

    private(set) var stage = Stage.idle
    private(set) var request = ""
    private(set) var steps: [String] = []
    /// The result still shows beside the notch.
    private(set) var announces = false
    /// The question has the row under the notch, for the first seconds.
    private(set) var isNew = false
    /// An effect that was just chosen in Settings.
    private(set) var preview: LightEffect?
    private(set) var settingsData = PilotSettings()

    private let models: any ModelInstalling
    private let pilot: any VoicePilot
    private let store: VersionedStore<PilotSettings>
    private let shows: Duration
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var hiding: Task<Void, Never>?
    @ObservationIgnored private var previewing: Task<Void, Never>?

    /// - Parameter shows: how long a result, a new question and a preview stay at the notch.
    public init(storage: URL, models: any ModelInstalling, pilot: any VoicePilot, shows: Duration = .seconds(4)) {
        self.models = models
        self.pilot = pilot
        self.shows = shows
        store = VersionedStore(name: "pilot", in: storage, version: 2, migrations: [1: { old in
            guard var settings = old as? [String: Any] else { throw CocoaError(.coderReadCorrupt) }
            settings["showsPet"] = true
            return settings
        }])
    }

    // MARK: Install

    public var downloadSize: Int64 { models.size }
    public var isInstalled: Bool { models.isInstalled }
    public func install(_ report: @escaping @MainActor (InstallProgress) -> Void) async throws { try await models.install(report) }
    public func uninstall() throws { try models.uninstall() }

    // MARK: Lifecycle

    public func start() async throws { settingsData = try store.load().value ?? PilotSettings() }

    public func stop() {
        cancel()
        previewing?.cancel()
        preview = nil
    }

    // MARK: Working

    var examples: [String] { pilot.examples }
    var isBusy: Bool { switch stage { case .idle, .finished: false; case .listening, .thinking, .working, .asking: true } }

    /// The shortcut starts listening, and stops whatever Pilot is doing.
    public func shortcutPressed() -> Bool {
        if isBusy { cancel() } else { begin(nil) }
        return true
    }

    func begin(_ request: String?) {
        cancel()
        previewing?.cancel()
        preview = nil
        stage = .listening
        let events = pilot.run(request)
        work = Task { [weak self] in
            for await event in events {
                guard !Task.isCancelled else { return }
                self?.handle(event)
            }
        }
    }

    func cancel() {
        work?.cancel()
        hiding?.cancel()
        stage = .idle
        request = ""
        steps = []
        announces = false
        isNew = false
    }

    func answer(_ yes: Bool) {
        guard case .asking = stage else { return }
        hiding?.cancel()
        isNew = false
        stage = .working
        pilot.answer(yes)
    }

    private func handle(_ event: PilotEvent) {
        switch event {
        case .heard(let text): request = text
        case .thinking: stage = .thinking
        case .step(let step):
            stage = .working
            steps.append(step)
        case .question(let question):
            stage = .asking(question)
            isNew = true
            later { $0.isNew = false }
        case .finished(let result):
            stage = .finished(result)
            announces = true
            later { $0.announces = false }
        }
    }

    private func later(_ change: @escaping (PilotCard) -> Void) {
        hiding?.cancel()
        hiding = Task { [weak self, shows] in
            try? await Task.sleep(for: shows)
            if !Task.isCancelled, let self { change(self) }
        }
    }

    // MARK: Light

    /// What choosing it in Settings does. For the check.
    public func show(_ effect: LightEffect) { choose(effect) }

    func choose(_ effect: LightEffect?) {
        settingsData.effect = effect
        save()
        previewing?.cancel()
        preview = effect
        previewing = Task { [weak self, shows] in
            try? await Task.sleep(for: shows)
            if !Task.isCancelled { self?.preview = nil }
        }
    }

    func showPet(_ on: Bool) {
        settingsData.showsPet = on
        save()
    }

    /// Awake while there is a request. It listens to you, and only peeks while it works.
    public var pet: PetPose? {
        guard settingsData.showsPet else { return nil }
        return switch stage {
        case .listening, .asking: .listen
        case .thinking, .working: .peek
        case .finished where announces: .peek
        case .idle, .finished: nil
        }
    }

    private func save() {
        do { try store.save(settingsData) } catch {
            Log.category("pilot").error("Unable to save the settings: \(error.localizedDescription, privacy: .public)")
        }
    }

    public var light: NotchLight? {
        guard let effect = settingsData.effect else { return nil }
        return switch stage {
        case .listening: NotchLight(effect, .listening)
        case .thinking: NotchLight(effect, .thinking)
        case .working: NotchLight(effect, .working)
        case .asking: NotchLight(effect, .asking)
        case .finished where announces: NotchLight(effect, .done)
        case .idle, .finished: preview.map { NotchLight($0, .listening) }
        }
    }

    public var live: LiveInfo? {
        switch stage {
        case .idle: nil
        case .listening: LiveInfo(urgency: 85, label: "Pilot is listening")
        case .thinking: LiveInfo(urgency: 60, label: "Pilot is thinking")
        case .working: LiveInfo(urgency: 60, label: "Pilot is working")
        case .asking(let question): LiveInfo(style: isNew ? .below : .beside, urgency: 85, label: "Pilot asks: \(question.title)", opensPage: true)
        case .finished: announces ? LiveInfo(urgency: 60, label: "Pilot is done") : nil
        }
    }

    // MARK: Views

    public func expanded(_ placement: CardPlacement) -> some View { PilotPage(card: self) }
    public func compact(_ slot: CompactSlot) -> some View { PilotCompact(card: self, slot: slot) }
    public func strip(_ side: StripSide) -> some View { PilotStrip(card: self, side: side) }
    public func settings() -> some View { PilotSettingsView(card: self) }
}
#endif
