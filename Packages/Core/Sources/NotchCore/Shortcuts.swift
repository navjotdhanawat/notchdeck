import Foundation
import Observation

/// A key that works in every app.
public nonisolated struct CardShortcut: Codable, Hashable, Sendable {
    public struct Modifiers: OptionSet, Codable, Hashable, Sendable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        public static let control = Modifiers(rawValue: 1)
        public static let option = Modifiers(rawValue: 2)
        public static let shift = Modifiers(rawValue: 4)
        public static let command = Modifiers(rawValue: 8)
    }

    /// A virtual key code.
    public let keyCode: UInt32
    /// How the key is written, for example "V".
    public let key: String
    public let modifiers: Modifiers

    public init(keyCode: UInt32, key: String, modifiers: Modifiers = [.control, .option]) {
        self.keyCode = keyCode
        self.key = key
        self.modifiers = modifiers
    }

    /// In Apple's order, for example ["⌃", "⌥", "V"].
    public var symbols: [String] {
        let all: [(Modifiers, String)] = [(.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘")]
        return all.filter { modifiers.contains($0.0) }.map(\.1) + [key]
    }
    public var label: String { symbols.joined() }

    /// Two of ⌃ ⌥ ⌘. With one, it would take ⌘C or a letter like é away from every app.
    public var isAllowed: Bool {
        [Modifiers.control, .option, .command].count { modifiers.contains($0) } >= 2
    }

    /// The same keys, however the last one is written.
    public func isSame(as other: CardShortcut) -> Bool { keyCode == other.keyCode && modifiers == other.modifiers }
}

/// Who else answers to a shortcut.
public nonisolated enum ShortcutConflict: Equatable, Sendable { case otherApp, macOS }

/// The shortcuts of the deck and its cards: what they are, and what the owner made of them.
@Observable
public final class Shortcuts {
    /// Stands for the deck itself among the cards.
    public static let deck: CardID = "deck"

    public struct Active: Equatable, Sendable {
        public let id: CardID
        public let shortcut: CardShortcut
    }

    /// Set by whoever registers them with macOS.
    public var conflicts: [CardID: ShortcutConflict] = [:]
    /// The owner presses new keys right now, so no shortcut may answer.
    public var isRecording = false
    /// Counts up to have the conflicts looked at again.
    public private(set) var checks = 0

    private var changed: [String: CardShortcut]
    private let registry: CardRegistry
    @ObservationIgnored private let save: ([String: CardShortcut]) -> Void
    private static let deckStandard = CardShortcut(keyCode: 2, key: "D")

    public init(registry: CardRegistry, changed: [String: CardShortcut] = [:], save: @escaping ([String: CardShortcut]) -> Void = { _ in }) {
        self.registry = registry
        self.changed = changed
        self.save = save
    }

    public convenience init(registry: CardRegistry, storedIn folder: URL) {
        let store = VersionedStore<[String: CardShortcut]>(name: "shortcuts", in: folder, version: 1)
        self.init(registry: registry, changed: store.value() ?? [:]) { store.keep($0) }
    }

    /// What the deck or a card comes with. A card without one cannot get one.
    public func standard(of id: CardID) -> CardShortcut? { id == Self.deck ? Self.deckStandard : registry.card(id)?.shortcut }

    public func shortcut(of id: CardID) -> CardShortcut? { standard(of: id).map { changed[id.rawValue] ?? $0 } }
    public func isChanged(_ id: CardID) -> Bool { changed[id.rawValue] != nil }

    /// The ones to listen for. An addon that is not installed takes no shortcut from other apps.
    public var active: [Active] {
        guard !isRecording else { return [] }
        return ([Self.deck] + registry.installedCards.map(\.id)).compactMap { id in shortcut(of: id).map { Active(id: id, shortcut: $0) } }
    }

    /// Changes it, unless the deck or another card has it. Then it gives back that one's name.
    public func change(_ id: CardID, to shortcut: CardShortcut) -> String? {
        let others = ([Self.deck] + registry.cards.map(\.id)).filter { $0 != id }
        if let owner = others.first(where: { self.shortcut(of: $0)?.isSame(as: shortcut) == true }) {
            return registry.card(owner)?.title ?? "The deck"
        }
        changed[id.rawValue] = standard(of: id).map { $0.isSame(as: shortcut) } == true ? nil : shortcut
        save(changed)
        return nil
    }

    public func checkAgain() { checks += 1 }
}
