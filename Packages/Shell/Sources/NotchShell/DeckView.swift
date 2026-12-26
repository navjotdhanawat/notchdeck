import NotchCore
import NotchDesign
import SwiftUI

/// The whole notch in every look. Sits at the top center of its window.
public struct DeckView: View {
    let model: DeckModel
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion

    /// The deck has arrived and stands still.
    @State private var isSettled = false
    /// The deck has come down far enough for the page pill.
    @State private var showsPill = false

    public init(model: DeckModel) { self.model = model }

    private var motion: Motion { Motion(reduced: systemReduceMotion || model.forceReduceMotion) }

    public var body: some View {
        let look = model.look
        ZStack(alignment: .top) {
            if motion.reduced {
                // Nothing travels: each size fades in over the closed notch.
                deck(.idle)
                if look != .idle {
                    deck(look)
                        .id(FadeKey(look: look, page: model.page))
                        .transition(.opacity)
                }
            } else {
                deck(look)
            }
            if showsPill, case .open(let size) = look {
                PagePill(model: model, motion: motion)
                    // Drops as one piece. Otherwise the mark, which has its own animation, lags behind.
                    .geometryGroup()
                    .offset(y: size.height + DeckLayout.pillGap)
                    .transition(motion.reduced ? .opacity : .asymmetric(
                        insertion: .opacity.combined(with: .offset(y: -20)).animation(motion.pill),
                        removal: .opacity.animation(motion.hover)))
            }
        }
        // Equally wide in every look, and placed without animation. Otherwise the deck slides in from the
        // side when the window around it grows.
        .frame(width: DeckLayout.width + DeckLayout.margin * 2, alignment: .top)
        // The innermost one whose value changed counts: opening and closing, then a new size, then a new page.
        .animation(model.phase == .closed ? motion.close : motion.open, value: model.phase)
        .animation(model.phase == .closed ? motion.live : motion.page, value: look)
        .animation(motion.page, value: model.page)
        .geometryGroup()
        .task(id: model.phase == .open) {
            showsPill = false
            guard model.phase == .open, (try? await Task.sleep(for: motion.pillWait)) != nil else { return }
            withAnimation(motion.pill) { showsPill = true }
        }
        .task(id: look.isLarge) {
            isSettled = false
            guard look.isLarge, (try? await Task.sleep(for: motion.openDuration)) != nil else { return }
            isSettled = true
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .environment(\.colorScheme, .dark)
        .environment(\.closeDeck, model.close)
    }

    private struct FadeKey: Hashable {
        let kind: Int
        let page: DeckPage
        init(look: DeckModel.Look, page: DeckPage) {
            kind = switch look { case .idle: 0; case .beside: 1; case .below: 2; case .open: 3; case .dropping: 4 }
            self.page = page
        }
    }

    private func deck(_ look: DeckModel.Look) -> some View {
        let size = model.size(of: look)
        let shape = DeckOutline(look: look)
        return ZStack(alignment: .top) {
            switch look {
            case .idle:
                Color.clear
                    .accessibilityElement()
                    .accessibilityLabel("NotchDeck")
                    .accessibilityAddTraits(.isButton)
            case .beside, .below:
                ClosedNotch(model: model).transition(.opacity)
            case .open:
                OpenDeck(model: model, motion: motion).transition(.opacity)
            case .dropping:
                DropZonesView(model: model, motion: motion).transition(.opacity)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .top)
        .padding(.horizontal, shape.flare)
        .clipShape(shape.outline)
        .background {
            DeckSurface(shape.outline, glass: shape.isLarge && isSettled)
                .shadow(color: .black.opacity(shape.isLarge ? 0.35 : 0), radius: 12, y: 4)
        }
    }
}

/// Corners and flares for each look.
struct DeckOutline {
    let flare: CGFloat
    let isLarge: Bool
    let outline: TrayShape

    init(look: DeckModel.Look) {
        let corner: CGFloat
        switch look {
        case .open, .dropping: corner = Radius.deck; isLarge = true
        case .below: corner = 24; isLarge = false
        case .idle, .beside: corner = 10; isLarge = false
        }
        flare = Self.flare(look: look)
        outline = TrayShape(flare: flare, corner: corner)
    }

    static func flare(look: DeckModel.Look) -> CGFloat {
        switch look { case .idle, .beside: 6; case .below, .open, .dropping: 10 }
    }
}

/// Live info of the most urgent card, around or under the camera.
struct ClosedNotch: View {
    let model: DeckModel

    var body: some View {
        if let card = model.registry.liveCard, let live = card.live {
            Group {
                switch live.style {
                case .beside:
                    HStack(spacing: 0) {
                        CardPart.compact(card, .leading)
                        Spacer(minLength: 0)
                        CardPart.compact(card, .trailing)
                    }
                    .padding(.horizontal, Space.sm)
                    .frame(height: model.geometry.height)
                case .below:
                    CardPart.compact(card, .below)
                        .padding(.horizontal, Space.xl)
                        .frame(height: 40)
                        .padding(.top, model.geometry.height)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("NotchDeck, \(live.label)")
            .accessibilityAddTraits(.isButton)
        }
    }
}

/// Draws one part of any card.
enum CardPart {
    static func compact(_ card: some NotchCard, _ slot: CompactSlot) -> AnyView { AnyView(card.compact(slot)) }
    static func expanded(_ card: some NotchCard, _ placement: CardPlacement) -> AnyView { AnyView(card.expanded(placement)) }
    static func strip(_ card: some NotchCard, _ side: StripSide) -> AnyView { AnyView(card.strip(side)) }
    static func settings(_ card: some NotchCard) -> AnyView { AnyView(card.settings()) }
    static func hasSettings(_ card: some NotchCard) -> Bool { type(of: card.settings()) != EmptyView.self }
}

/// The strip beside the camera with the page's buttons, then the page.
struct OpenDeck: View {
    let model: DeckModel
    let motion: Motion

    var body: some View {
        let size = model.pageSize
        VStack(spacing: 0) {
            HStack(spacing: Space.sm) {
                strip(.leading)
                Spacer(minLength: model.geometry.hasNotch ? model.geometry.width : Space.lg)
                strip(.trailing)
            }
            .padding(.horizontal, Space.lg)
            .frame(height: max(32, model.geometry.height))
            .padding(.top, 4)
            Group {
                if let card = model.pageCard { CardPage(model: model, card: card) } else { HomePage(model: model) }
            }
            .animation(motion.swap, value: size)
            .padding(.horizontal, Space.lg)
            .padding(.top, Space.sm)
            .padding(.bottom, Space.lg)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: size.width, height: size.height)
        .id(model.page)
        .transition(motion.reduced ? .opacity : .asymmetric(
            insertion: .opacity.combined(with: .offset(x: model.forward ? 60 : -60)),
            removal: .opacity.combined(with: .offset(x: model.forward ? -60 : 60))))
    }

    @ViewBuilder private func strip(_ side: StripSide) -> some View {
        if let card = model.pageCard {
            if model.registry.phase(of: card.id) == .running { CardPart.strip(card, side) }
        } else if side == .leading {
            Text(Date.now, format: .dateTime.weekday(.abbreviated).day().month(.abbreviated))
                .font(.deckMono)
                .foregroundStyle(Palette.inkSoft.color)
        }
    }
}

/// A card's page, or what stands in for it while it cannot run.
struct CardPage: View {
    let model: DeckModel
    let card: any NotchCard

    var body: some View {
        switch model.registry.phase(of: card.id) {
        case .running:
            CardPart.expanded(card, .page)
        case .off:
            CardStateView(CardMessage(icon: card.icon, title: card.title, detail: card.summary, action: "Turn On"),
                          accent: card.accent) { model.registry.turnOn(card.id) }
        case .starting:
            HStack(spacing: Space.md) { ForEach(0..<4, id: \.self) { _ in Placeholder(height: 64) } }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Loading \(card.title)")
        case .installing(let progress):
            VStack(spacing: Space.xs) {
                CardStateView(CardMessage(icon: card.icon, title: "Installing \(card.title)", detail: progress.step, action: "Cancel", isQuiet: true),
                              accent: card.accent) { model.registry.turnOff(card.id) }
                ProgressLine(progress.fraction, label: "Installing \(card.title)")
            }
        case .needsPermission(let need):
            CardStateView(CardMessage(icon: "lock", title: "\(need.name) access is off", detail: need.reason,
                                      action: need.isDenied ? "Open System Settings" : "Allow Access"),
                          accent: card.accent) {
                if need.isDenied, let url = need.settingsURL { NSWorkspace.shared.open(url) } else { model.registry.retry(card.id) }
            }
        case .failed(let reason):
            CardStateView(CardMessage(icon: "exclamationmark.triangle", title: "Unable to \(model.registry.isInstalled(card.id) ? "start" : "install") \(card.title)",
                                      detail: reason, action: "Try Again"),
                          accent: card.accent) { model.registry.retry(card.id) }
        }
    }
}

struct DropZonesView: View {
    let model: DeckModel
    let motion: Motion

    var body: some View {
        let zones = model.dropZones
        HStack(spacing: DropZoneLayout.gap) {
            ForEach(Array(zip(zones, DropZoneLayout.widths(zones))), id: \.0.id) { zone, width in
                let hot = model.hoveredZone == zone.id
                let outline = RoundedRectangle(cornerRadius: 20, style: .continuous)
                VStack(spacing: Space.xs) {
                    Image(systemName: zone.icon).font(.system(size: 24)).frame(height: 36)
                    Text(zone.title).font(.deckHeadline)
                    Text(zone.detail)
                        .font(.deckCaption)
                        .foregroundStyle((hot ? Palette.inkOnAccent : Palette.inkSoft).color)
                }
                .foregroundStyle((hot ? Palette.inkOnAccent : Palette.ink).color)
                .frame(width: width)
                .frame(maxHeight: .infinity)
                .background(hot ? Palette.highlight.color : Palette.well, in: outline)
                .overlay {
                    outline.strokeBorder(Palette.ink.color.opacity(hot ? 0 : 0.3),
                                         style: StrokeStyle(lineWidth: 1, dash: zone.isMain ? [5, 4] : []))
                }
                .animation(motion.press) { $0.scaleEffect(hot && !motion.reduced ? 1.06 : 1) }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.top, 44)
        .padding([.horizontal, .bottom], DropZoneLayout.inset)
        .animation(motion.hover, value: model.hoveredZone)
    }
}
