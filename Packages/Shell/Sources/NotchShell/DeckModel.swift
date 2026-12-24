import NotchCore
import NotchDesign
import Observation
import SwiftUI

public nonisolated enum DeckPage: Hashable, Sendable { case home, card(CardID) }

/// What one display's deck shows. Cards come from the registry, which all displays share.
@Observable
public final class DeckModel {
    public enum Phase: Equatable { case closed, open, dropping }

    /// The shape the deck has right now.
    public enum Look: Equatable {
        case idle
        /// Live info left and right of the camera.
        case beside
        /// Live info in a row under the camera.
        case below
        case open(CGSize)
        case dropping

        var isLarge: Bool { switch self { case .open, .dropping: true; case .idle, .beside, .below: false } }
    }

    public let registry: CardRegistry
    public internal(set) var geometry: NotchGeometry
    public internal(set) var phase = Phase.closed
    private var wanted = DeckPage.home
    /// Which way the last page change went.
    private(set) var forward = true
    var hoveredZone: DropZone.ID?
    /// For the self-test and screenshots.
    public var forceReduceMotion = false
    /// Told which card's settings to show, or none for the top.
    var openSettings: (CardID?) -> Void = { _ in }
    @ObservationIgnored var close = CloseDeckAction()

    public init(registry: CardRegistry, geometry: NotchGeometry) {
        self.registry = registry
        self.geometry = geometry
    }

    // MARK: Pages

    /// Cards that are on, and those that wait for a first Turn On. One page alone needs no Home.
    public var pages: [DeckPage] {
        let cards = registry.cards.filter { registry.phase(of: $0.id).isOn || registry.isUndecided($0.id) }
        return cards.count == 1 ? [.card(cards[0].id)] : [.home] + cards.map { .card($0.id) }
    }

    /// Falls back to the first page when the card it showed was turned off.
    public var page: DeckPage { pages.contains(wanted) ? wanted : pages[0] }

    public var pageCard: (any NotchCard)? {
        if case .card(let id) = page { registry.card(id) } else { nil }
    }

    public func show(_ next: DeckPage, byShortcut: Bool = false) {
        let pages = pages
        guard let to = pages.firstIndex(of: next) else { return }
        if let from = pages.firstIndex(of: page), from != to { forward = to > from }
        wanted = next
        if phase == .open { announcePage(byShortcut: byShortcut) }
    }

    /// Next or previous, around the ends.
    func step(_ delta: Int) {
        let pages = pages
        guard pages.count > 1, let from = pages.firstIndex(of: page) else { return }
        show(pages[((from + delta) % pages.count + pages.count) % pages.count])
        forward = delta > 0
    }

    /// 1 is the first page. Numbers without a page do nothing.
    func show(number: Int) {
        if pages.indices.contains(number - 1) { show(pages[number - 1]) }
    }

    /// Opens Settings at the card in front. The deck would lie over the window, so it closes.
    func showSettings() {
        let card = pageCard?.id
        close()
        openSettings(card)
    }

    func announcePage(byShortcut: Bool = false) {
        guard let card = pageCard, registry.phase(of: card.id) == .running else { return }
        card.pageAppeared(byShortcut: byShortcut)
    }

    // MARK: Looks

    public var look: Look {
        switch phase {
        case .open: return .open(pageSize)
        case .dropping: return .dropping
        case .closed:
            switch registry.liveCard?.live?.style {
            case .beside: return .beside
            case .below: return .below
            case nil: return .idle
            }
        }
    }

    var pageSize: CGSize {
        // With one page the page pill never has to stay in place.
        let least = pages.count > 1 ? DeckLayout.pageHeight : DeckLayout.messageHeight
        guard let card = pageCard, registry.phase(of: card.id) == .running else { return CGSize(width: DeckLayout.width, height: least) }
        return CGSize(width: min(card.pageSize.width, DeckLayout.width), height: min(max(card.pageSize.height, least), DeckLayout.maxHeight))
    }

    /// Home, widest first: stretching widgets, then fixed ones by width.
    var widgetCards: [any NotchCard] {
        func width(_ card: any NotchCard) -> CGFloat {
            if case .fixed(let width) = card.widgetWidth { width } else { .infinity }
        }
        return registry.cards
            .filter { $0.widgetWidth != nil && (registry.phase(of: $0.id).isOn || registry.isUndecided($0.id)) }
            .enumerated()
            .sorted { (width($0.element), -$0.offset) > (width($1.element), -$1.offset) }
            .map(\.element)
    }

    func size(of look: Look) -> CGSize {
        switch look {
        case .idle: CGSize(width: geometry.width, height: geometry.height)
        // A drawn notch has no camera, so live info fits inside it.
        case .beside: CGSize(width: geometry.width + (geometry.hasNotch ? DeckLayout.wing * 2 : 0), height: geometry.height)
        case .below: CGSize(width: max(geometry.width + 72, DeckLayout.belowWidth),
                            height: geometry.height + DeckLayout.belowHeight)
        case .open(let size): size
        case .dropping: CGSize(width: DeckLayout.width, height: DeckLayout.dropHeight)
        }
    }

    /// Where the pointer counts as being on the deck, from the middle of the display's top edge downward.
    /// An open deck keeps its full width on narrow pages, so changing pages never leaves the pointer outside.
    var reach: CGRect {
        var size = size(of: look)
        if case .open = look {
            size = CGSize(width: DeckLayout.width + 2 * DeckLayout.pillGap,
                          height: size.height + DeckLayout.pillGap + DeckLayout.pillHeight + DeckLayout.pillGap)
        }
        // One more point on top: the pointer stops at the very edge.
        return CGRect(x: -size.width / 2, y: -1, width: size.width, height: size.height + 1)
    }

    // MARK: Drop zones

    var dropZones: [DropZone] { registry.fileReceiver?.dropZones ?? [] }
}

/// Where the drop zones sit, shared by drawing and hit testing.
nonisolated enum DropZoneLayout {
    static let inset: CGFloat = 16
    static let gap: CGFloat = 12
    static let small: CGFloat = 140

    static func widths(_ zones: [DropZone]) -> [CGFloat] {
        guard !zones.isEmpty else { return [] }
        let room = DeckLayout.width - inset * 2 - gap * CGFloat(zones.count - 1)
        let mains = zones.count(where: \.isMain)
        guard mains > 0, mains < zones.count else { return zones.map { _ in room / CGFloat(zones.count) } }
        let large = (room - small * CGFloat(zones.count - mains)) / CGFloat(mains)
        return zones.map { $0.isMain ? large : small }
    }

    /// The zone at `x`, from the left edge of the deck. Gaps belong to the nearer zone.
    static func zone(at x: CGFloat, in zones: [DropZone]) -> DropZone.ID? {
        guard x >= 0, x <= DeckLayout.width else { return nil }
        var edge = inset - gap / 2
        for (zone, width) in zip(zones, widths(zones)) {
            edge += width + gap
            if x < edge { return zone.id }
        }
        return zones.last?.id
    }
}
