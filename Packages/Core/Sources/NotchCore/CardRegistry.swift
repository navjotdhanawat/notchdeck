import Foundation
import Observation

public nonisolated enum CardPhase: Equatable, Sendable {
    case off
    /// An addon that is being downloaded and made ready.
    case installing(InstallProgress)
    case starting
    case running
    case needsPermission(Need)
    case failed(String)

    public struct Need: Equatable, Sendable {
        public let name: String
        public let reason: String
        public let settingsURL: URL?
        /// Denied can only be changed in System Settings. Otherwise macOS can still ask.
        public let isDenied: Bool
    }

    /// Whether anything of the card may be alive.
    public var isOn: Bool { self != .off }
}

/// Which cards are on, and in what order. Saved between launches.
public nonisolated struct DeckSettings: Codable, Equatable, Sendable {
    public var order: [CardID] = []
    /// Only cards the owner decided about. Others use their default.
    public var isOn: [String: Bool] = [:]
    public init() {}
}

/// Owns the cards: their order, whether they are on, and starting and stopping them.
@Observable
public final class CardRegistry {
    public private(set) var cards: [any NotchCard]
    private var phases: [CardID: CardPhase] = [:]
    private var settings: DeckSettings
    /// Read from disk at launch and after every install, so views hear about it.
    private var missing: Set<CardID> = []

    @ObservationIgnored private var tasks: [CardID: Task<Void, Never>] = [:]
    /// Changes with every start and stop, so a late start knows it is no longer wanted.
    @ObservationIgnored private var runs: [CardID: Int] = [:]
    @ObservationIgnored private let save: (DeckSettings) -> Void

    public init(cards: [any NotchCard], settings: DeckSettings = DeckSettings(),
                save: @escaping (DeckSettings) -> Void = { _ in }) {
        self.settings = settings
        self.save = save
        // New cards go to the end, in the order the app lists them.
        let known = settings.order.compactMap { id in cards.first { $0.id == id } }
        self.cards = known + cards.filter { !settings.order.contains($0.id) }
        missing = Set(addons.filter { !$0.isInstalled }.map(\.id))
    }

    // MARK: Reading

    public func card(_ id: CardID) -> (any NotchCard)? { cards.first { $0.id == id } }
    public func phase(of id: CardID) -> CardPhase { phases[id] ?? .off }
    public var cardsOn: [any NotchCard] { cards.filter { phase(of: $0.id).isOn } }
    public var runningCards: [any NotchCard] { cards.filter { phase(of: $0.id) == .running } }

    public var addons: [any AddonCard] { cards.compactMap { $0 as? any AddonCard } }
    /// Always true for a card that is not an addon.
    public func isInstalled(_ id: CardID) -> Bool { !missing.contains(id) }
    /// Everything but the addons that are not installed.
    public var installedCards: [any NotchCard] { cards.filter { isInstalled($0.id) } }

    /// Off, and never decided about: the deck may offer to turn it on.
    public func isUndecided(_ id: CardID) -> Bool {
        settings.isOn[id.rawValue] == nil && !phase(of: id).isOn && isInstalled(id)
    }

    /// The running card whose live info matters most. Earlier cards win a tie.
    public var liveCard: (any NotchCard)? {
        runningCards.reduce(nil) { best, card in
            guard let live = card.live else { return best }
            guard let top = best?.live else { return card }
            return live.urgency > top.urgency ? card : best
        }
    }

    /// The light of the first running card that asks for one.
    public var light: NotchLight? { runningCards.lazy.compactMap(\.light).first }

    public var pet: PetPose? { runningCards.lazy.compactMap(\.pet).first }

    /// The running card that takes dropped files, if there is one.
    public var fileReceiver: (any FileDropReceiving)? {
        runningCards.lazy.compactMap { $0 as? any FileDropReceiving }.first
    }

    // MARK: Changing

    /// At launch. Never shows a permission prompt, and never downloads anything.
    public func startCards() {
        for card in cards where settings.isOn[card.id.rawValue] ?? (isInstalled(card.id) && card.requiredPermissions.isEmpty) {
            guard isInstalled(card.id) else {
                phases[card.id] = .failed("The download did not finish.")
                continue
            }
            start(card, mayAsk: false)
        }
    }

    public func stopCards() {
        for card in cardsOn { stop(card) }
    }

    /// The owner turned the card on, so macOS may ask for its permissions now. An addon is installed first.
    public func turnOn(_ id: CardID) {
        guard let card = card(id) else { return }
        settings.isOn[id.rawValue] = true
        save(settings)
        if !phase(of: id).isOn { start(card, mayAsk: true) }
    }

    public func turnOff(_ id: CardID) {
        guard let card = card(id) else { return }
        settings.isOn[id.rawValue] = false
        save(settings)
        stop(card)
    }

    /// Turns an addon off and removes its files. It is as if it had never been installed.
    public func uninstall(_ id: CardID) {
        guard let addon = card(id) as? any AddonCard, isInstalled(id) else { return }
        settings.isOn[id.rawValue] = nil
        save(settings)
        let last = tasks[id]
        stop(addon)
        // At once, or the deck would offer to turn it on until its files are gone.
        missing.insert(id)
        let run = runs[id]
        tasks[id] = Task { [weak self] in
            // A start that was just cancelled may still have the files open.
            await last?.value
            guard let self, runs[id] == run else { return }
            do {
                try addon.uninstall()
            } catch {
                phases[id] = .failed(error.localizedDescription)
            }
            readInstalled(addon)
        }
    }

    /// Try Again, after an error or once a permission was given.
    public func retry(_ id: CardID) {
        guard let card = card(id) else { return }
        switch phase(of: id) {
        case .failed, .needsPermission: start(card, mayAsk: true)
        case .off, .installing, .starting, .running: break
        }
    }

    /// Checks again without asking, for example after a visit to System Settings.
    public func recheckPermissions() {
        for card in cards {
            if case .needsPermission = phase(of: card.id) { start(card, mayAsk: false) }
        }
    }

    /// - Parameter index: among the installed cards, which are the ones the owner sees.
    public func move(_ id: CardID, to index: Int) {
        guard let from = cards.firstIndex(where: { $0.id == id }) else { return }
        let card = cards.remove(at: from)
        let seen = installedCards
        let next = seen.indices.contains(max(index, 0)) ? seen[max(index, 0)].id : nil
        cards.insert(card, at: cards.firstIndex { $0.id == next } ?? cards.count)
        settings.order = cards.map(\.id)
        save(settings)
    }

    // MARK: Lifecycle

    private func start(_ card: any NotchCard, mayAsk: Bool) {
        let id = card.id
        let run = nextRun(id)
        let previous = tasks[id]
        previous?.cancel()
        // A card waiting for a permission keeps saying so while it is checked again.
        if case .needsPermission = phase(of: id), !mayAsk {} else { phases[id] = isInstalled(id) ? .starting : .installing(InstallProgress(step: "Preparing", fraction: 0)) }
        tasks[id] = Task { [weak self] in
            // Starts never overlap: an unwanted one ends, and is stopped, before the next begins.
            await previous?.value
            guard self?.runs[id] == run else { return }
            if let addon = card as? any AddonCard, self?.isInstalled(id) == false {
                guard await self?.install(addon, run: run) == true else { return }
            }
            for permission in card.requiredPermissions {
                var status = await permission.status()
                if status == .notDetermined, mayAsk { status = await permission.request() }
                guard self?.runs[id] == run else { return }
                if status == .denied || status == .notDetermined {
                    self?.phases[id] = .needsPermission(.init(
                        name: permission.name, reason: permission.reason,
                        settingsURL: permission.settingsURL, isDenied: status == .denied))
                    return
                }
            }
            do {
                try await card.start()
                // Turned off while it was starting.
                guard self?.runs[id] == run else { return card.stop() }
                self?.phases[id] = .running
            } catch {
                card.stop()
                guard self?.runs[id] == run else { return }
                self?.phases[id] = .failed(error.localizedDescription)
            }
        }
    }

    /// Returns whether the addon is there now and still wanted.
    private func install(_ addon: any AddonCard, run: Int) async -> Bool {
        let id = addon.id
        do {
            try await addon.install { [weak self] progress in
                if self?.runs[id] == run { self?.phases[id] = .installing(progress) }
            }
        } catch {
            if runs[id] == run { phases[id] = .failed(error.localizedDescription) }
        }
        readInstalled(addon)
        guard runs[id] == run, isInstalled(id) else { return false }
        phases[id] = .starting
        return true
    }

    private func readInstalled(_ addon: any AddonCard) {
        if addon.isInstalled { missing.remove(addon.id) } else { missing.insert(addon.id) }
    }

    private func stop(_ card: any NotchCard) {
        _ = nextRun(card.id)
        tasks[card.id]?.cancel()
        card.stop()
        phases[card.id] = .off
    }

    private func nextRun(_ id: CardID) -> Int {
        runs[id, default: 0] += 1
        return runs[id]!
    }
}

public extension CardRegistry {
    /// Keeps the owner's choices in `deck.json`. An unreadable file means a fresh start.
    convenience init(cards: [any NotchCard], storedIn folder: URL) {
        let store = VersionedStore<DeckSettings>(name: "deck", in: folder, version: 1)
        let log = Log.category("settings")
        var settings = DeckSettings()
        do { settings = try store.load().value ?? settings } catch {
            log.error("Unable to read deck settings: \(error.localizedDescription, privacy: .public)")
        }
        self.init(cards: cards, settings: settings) { settings in
            do { try store.save(settings) } catch {
                log.error("Unable to save deck settings: \(error.localizedDescription, privacy: .public)")
            }
        }
    }
}
