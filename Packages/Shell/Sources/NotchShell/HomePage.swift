import NotchCore
import NotchDesign
import SwiftUI

/// Several cards' widgets side by side.
struct HomePage: View {
    let model: DeckModel

    var body: some View {
        let cards = model.widgetCards
        if cards.isEmpty {
            CardStateView(CardMessage(icon: "rectangle.stack", title: "Nothing on Home yet",
                                      detail: "Turn on the cards you want to see here.", action: "Open Settings"),
                          accent: Palette.highlight.color) { model.showSettings() }
        } else {
            let widths = HomeLayout.widths(cards.compactMap(\.widgetWidth), in: model.pageSize.width - 2 * Space.lg)
            HStack(spacing: Space.lg) {
                ForEach(Array(cards.enumerated()), id: \.element.id) { index, card in
                    if index > 0 {
                        Rectangle().fill(Palette.wellStrong).frame(width: 1).padding(.vertical, Space.xs)
                    }
                    widget(card, width: widths[index])
                }
                if !cards.contains(where: { $0.widgetWidth == .flexible }) { Spacer(minLength: 0) }
            }
        }
    }

    @ViewBuilder private func widget(_ card: any NotchCard, width: CGFloat?) -> some View {
        let content = WidgetContent(model: model, card: card)
        if let width {
            content.frame(width: width).frame(maxHeight: .infinity)
        } else {
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

nonisolated enum HomeLayout {
    /// The least a flexible widget can work with.
    static let flexible: CGFloat = 160

    /// A width for each widget, `nil` for the flexible ones. When there are many, the wide ones
    /// give up the same share, so the flexible ones stay readable. Small ones keep their size.
    static func widths(_ wanted: [WidgetWidth], in total: CGFloat) -> [CGFloat?] {
        let fixed: [CGFloat?] = wanted.map { if case .fixed(let width) = $0 { width } else { nil } }
        let gaps = CGFloat(max(wanted.count - 1, 0)) * (2 * Space.lg + 1)
        let small = fixed.compactMap { $0 }.filter { $0 <= 100 }.reduce(0, +), wide = fixed.compactMap { $0 }.filter { $0 > 100 }.reduce(0, +)
        let room = total - gaps - small - CGFloat(fixed.count { $0 == nil }) * flexible
        guard wide > room, wide > 0 else { return fixed }
        return fixed.map { width in width.map { $0 > 100 ? max(($0 * room / wide).rounded(.down), 0) : $0 } }
    }
}

private struct WidgetContent: View {
    let model: DeckModel
    let card: any NotchCard

    var body: some View {
        switch model.registry.phase(of: card.id) {
        case .running: CardPart.expanded(card, .widget)
        case .starting: Placeholder(height: 104)
        case .installing: note("Installing", action: "Show") { model.show(.card(card.id)) }
        case .off: note("Off", action: "Turn On") { model.registry.turnOn(card.id) }
        case .needsPermission: note("Needs permission", action: "Show") { model.show(.card(card.id)) }
        case .failed: note("Not working", action: "Show") { model.show(.card(card.id)) }
        }
    }

    private func note(_ detail: String, action: String, perform: @escaping () -> Void) -> some View {
        WidgetMessage(icon: card.icon, title: card.title, accent: card.accent) {
            Button(action, action: perform)
                .buttonStyle(PillButtonStyle(prominent: false))
                .help(detail)
                .accessibilityLabel("\(action) \(card.title)")
                .accessibilityHint(detail)
        }
    }
}

/// The small glass bar under the deck. Moves between pages, and opens Settings from each of them.
struct PagePill: View {
    let model: DeckModel
    let motion: Motion

    var body: some View {
        HStack(spacing: 2) {
            if model.pages.count > 1 {
                ForEach(Array(model.pages.enumerated()), id: \.element) { index, page in
                    button(page, number: index + 1)
                }
                Rectangle().fill(Palette.wellStrong).frame(width: 1, height: 14).padding(.horizontal, Space.xs)
            }
            PagePillButton(title: "Settings", icon: "gearshape.fill", help: settingsHelp) { model.showSettings() }
        }
        .backgroundPreferenceValue(CurrentButton.self) { bounds in
            GeometryReader { space in
                if let bounds { highlight(space[bounds]) }
            }
        }
        .padding(4)
        // From the last page to the first it travels far, and would bounce out of the pill.
        .clipShape(.capsule)
        .background { GlassPill() }
        .frame(height: DeckLayout.pillHeight)
        .shadow(color: .black.opacity(0.25), radius: 6, y: 2)
    }

    /// One mark that slides to the current page. With Reduce Motion each page has its own, and they cross-fade.
    private func highlight(_ place: CGRect) -> some View {
        Capsule().fill(Palette.wellStrong)
            .frame(width: place.width, height: place.height)
            .offset(x: place.minX, y: place.minY)
            .animation(motion.reduced ? nil : motion.page, value: place)
            .id(motion.reduced ? model.page : DeckPage.home)
            .transition(.opacity)
    }

    private var settingsHelp: String {
        if let card = model.pageCard { "Open Settings for \(card.title) (⌘,)" } else { "Open Settings (⌘,)" }
    }

    @ViewBuilder private func button(_ page: DeckPage, number: Int) -> some View {
        if case .card(let id) = page, let card = model.registry.card(id) {
            PagePillButton(title: card.title, icon: card.icon, help: help(card.title, number),
                           badge: model.registry.phase(of: id) == .running ? card.badge : 0, current: model.page == page) { model.show(page) }
        } else {
            PagePillButton(title: "Home", icon: "house.fill", help: help("Home", number), current: model.page == page) { model.show(page) }
        }
    }

    private func help(_ title: String, _ number: Int) -> String { number <= 9 ? "Show \(title) (⌘\(number))" : "Show \(title)" }
}

/// Where the current page's button is.
private nonisolated struct CurrentButton: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) { value = value ?? nextValue() }
}

private struct PagePillButton: View {
    let title: String
    let icon: String
    let help: String
    var badge = 0
    var current = false
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon).font(.deckCaptionStrong)
                if badge > 0 { Text("\(badge)").font(.system(size: 10, weight: .semibold, design: .monospaced)) }
            }
            .foregroundStyle((current || hovering ? Palette.ink : Palette.inkSoft).color)
            .padding(.horizontal, Space.sm)
            .frame(minWidth: 32)
            .frame(height: 24)
            .contentShape(.capsule)
        }
        .buttonStyle(PressButtonStyle())
        .anchorPreference(key: CurrentButton.self, value: .bounds) { current ? $0 : nil }
        .onHover { hovering = $0 }
        .animation(Motion(reduced: false).hover, value: hovering)
        .accessibilityLabel(badge > 0 ? "\(title), \(badge)" : title)
        .accessibilityAddTraits(current ? .isSelected : [])
        .help(help)
    }
}
