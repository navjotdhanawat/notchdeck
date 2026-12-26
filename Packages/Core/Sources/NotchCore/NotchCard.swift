import SwiftUI

/// Names a card in settings and on disk. Never change one after release.
public nonisolated struct CardID: RawRepresentable, Hashable, Codable, Sendable, ExpressibleByStringLiteral {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(stringLiteral value: String) { rawValue = value }

    public init(from decoder: any Decoder) throws { rawValue = try decoder.singleValueContainer().decode(String.self) }
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

/// Where the closed notch asks a card to draw.
public nonisolated enum CompactSlot: Sendable { case leading, trailing, below }

/// The two sides of the camera, on the card's own page.
public nonisolated enum StripSide: Sendable { case leading, trailing }

/// A full page, or the card's smaller version on Home.
public nonisolated enum CardPlacement: Sendable { case page, widget }

/// What a card wants the closed notch to show right now.
public nonisolated struct LiveInfo: Equatable, Sendable {
    public enum Style: Sendable {
        /// A small picture left of the camera and a small detail right of it.
        case beside
        /// A row under the camera, for something that just changed and leaves again.
        case below
    }

    public let style: Style
    /// The highest one wins when several cards have something to show.
    public let urgency: Int
    /// What VoiceOver says.
    public let label: String
    /// Something waits for an answer, so the deck opens on this card while it shows.
    public let opensPage: Bool

    public init(style: Style = .beside, urgency: Int, label: String, opensPage: Bool = false) {
        self.style = style
        self.urgency = urgency
        self.label = label
        self.opensPage = opensPage
    }
}

/// How wide a card's widget is on Home.
public nonisolated enum WidgetWidth: Equatable, Sendable { case flexible, fixed(CGFloat) }

/// A key that opens the deck on one card from any app.
public nonisolated struct CardShortcut: Equatable, Sendable {
    /// A virtual key code, pressed together with Control and Option.
    public let keyCode: UInt32
    /// How it is written, for example "⌃⌥V".
    public let label: String
    public init(keyCode: UInt32, label: String) {
        self.keyCode = keyCode
        self.label = label
    }
}

/// One tool in the deck. See ADDING_A_CARD.md.
///
/// Everything after `stop()` has a default, so a small card stays small.
@MainActor public protocol NotchCard: AnyObject, Observable {
    associatedtype Compact: View
    associatedtype Expanded: View
    associatedtype Strip: View
    associatedtype SettingsContent: View

    var id: CardID { get }
    var title: String { get }
    /// One short sentence, shown before the card is turned on and in Settings.
    var summary: String { get }
    /// An SF Symbol name.
    var icon: String { get }
    var accent: Color { get }

    /// Asked for only when the card is turned on. A card that has any starts turned off.
    var requiredPermissions: [any Permission] { get }

    /// Begin work. A thrown error is shown on this card's page, with Try Again.
    func start() async throws
    /// End all work: timers, observers and tasks. Must be safe to call twice.
    func stop()

    @ViewBuilder func expanded(_ placement: CardPlacement) -> Expanded

    /// Up to 640 by 280. Pages lower than 216 are made that high, so the page pill does not move.
    var pageSize: CGSize { get }
    /// `nil` keeps the card off Home.
    var widgetWidth: WidgetWidth? { get }
    /// A count for the page pill. Zero shows nothing.
    var badge: Int { get }
    var live: LiveInfo? { get }
    /// Light around the closed notch. Only while something is going on: it is hard to look away from.
    var light: NotchLight? { get }
    /// A small figure that comes out from behind the closed notch. `nil` sends it back in.
    var pet: PetPose? { get }
    var shortcut: CardShortcut? { get }
    /// Its shortcut was pressed while it runs. Return true when that did the job, and the deck stays as it is.
    func shortcutPressed() -> Bool
    /// The page came forward. `byShortcut` means the keyboard is on this card.
    func pageAppeared(byShortcut: Bool)
    /// The deck closed. A good time to drop searches and undo.
    func deckClosed()

    @ViewBuilder func compact(_ slot: CompactSlot) -> Compact
    @ViewBuilder func strip(_ side: StripSide) -> Strip
    @ViewBuilder func settings() -> SettingsContent
}

public extension NotchCard {
    var requiredPermissions: [any Permission] { [] }
    var pageSize: CGSize { CGSize(width: 640, height: 208) }
    var widgetWidth: WidgetWidth? { nil }
    var badge: Int { 0 }
    var live: LiveInfo? { nil }
    var light: NotchLight? { nil }
    var pet: PetPose? { nil }
    var shortcut: CardShortcut? { nil }
    func shortcutPressed() -> Bool { false }
    func pageAppeared(byShortcut: Bool) {}
    func deckClosed() {}
    func compact(_ slot: CompactSlot) -> EmptyView { EmptyView() }
    func strip(_ side: StripSide) -> EmptyView { EmptyView() }
    func settings() -> EmptyView { EmptyView() }
}

/// One target shown while files are dragged over the deck.
public nonisolated struct DropZone: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let detail: String
    public let icon: String
    /// The main zone is drawn larger.
    public let isMain: Bool

    public init(id: String, title: String, detail: String, icon: String, isMain: Bool = false) {
        self.id = id
        self.title = title
        self.detail = detail
        self.icon = icon
        self.isMain = isMain
    }
}

/// A card that takes dropped files brings its own zones, so the shell never names it.
@MainActor public protocol FileDropReceiving: NotchCard {
    var dropZones: [DropZone] { get }
    func drop(_ files: [URL], on zone: DropZone.ID)
}

/// Closes the deck and gives the keyboard back to the app in front.
public nonisolated struct CloseDeckAction: Equatable, Sendable {
    private let deck: ObjectIdentifier?
    private let close: @MainActor @Sendable () -> Void

    public init(for deck: AnyObject? = nil, _ close: @escaping @MainActor @Sendable () -> Void = {}) {
        self.deck = deck.map(ObjectIdentifier.init)
        self.close = close
    }
    @MainActor public func callAsFunction() { close() }
    /// Two actions for one deck are the same, so views are not redrawn for a new closure.
    public static func == (left: Self, right: Self) -> Bool { left.deck == right.deck }
}

public extension EnvironmentValues {
    @Entry var closeDeck = CloseDeckAction()
}
