import Foundation
import Observation

/// How the light and the pet look, for every card that uses them. The owner chooses it once, in Settings.
/// A card only says what is going on.
@Observable
public final class NotchLook {
    public nonisolated struct Choice: Codable, Equatable, Sendable {
        /// `nil` is no light.
        public var effect: LightEffect? = .aurora
        public var showsPet = true
        public init() {}
    }

    public private(set) var choice: Choice
    /// An effect that was just chosen, shown around the notch for a moment.
    public private(set) var preview: LightEffect?

    @ObservationIgnored private var previewing: Task<Void, Never>?
    @ObservationIgnored private let shows: Duration
    @ObservationIgnored private let save: (Choice) -> Void

    /// - Parameter shows: how long a preview stays.
    public init(_ choice: Choice = Choice(), shows: Duration = .seconds(4), save: @escaping (Choice) -> Void = { _ in }) {
        self.choice = choice
        self.shows = shows
        self.save = save
    }

    public convenience init(storedIn folder: URL) {
        let store = VersionedStore<Choice>(name: "look", in: folder, version: 1)
        self.init(store.value() ?? Choice()) { store.keep($0) }
    }

    public func choose(_ effect: LightEffect?) {
        choice.effect = effect
        save(choice)
        previewing?.cancel()
        preview = effect
        previewing = Task { [weak self, shows] in
            try? await Task.sleep(for: shows)
            if !Task.isCancelled { self?.preview = nil }
        }
    }

    public func showPet(_ on: Bool) {
        choice.showsPet = on
        save(choice)
    }

    /// What to draw for what a card says.
    public func light(for mood: LightMood?) -> NotchLight? {
        if let mood { return choice.effect.map { NotchLight($0, mood) } }
        return preview.map { NotchLight($0, .listening) }
    }
}

extension VersionedStore {
    /// For the owner's choices: an unreadable file means a fresh start.
    @MainActor func value() -> Payload? {
        do { return try load().value } catch {
            Log.category("settings").error("Unable to read \(url.lastPathComponent, privacy: .public): \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    @MainActor func keep(_ payload: Payload) {
        do { try save(payload) } catch {
            Log.category("settings").error("Unable to save \(url.lastPathComponent, privacy: .public): \(error.localizedDescription, privacy: .public)")
        }
    }
}
