import SwiftUI

/// What a card shows instead of its content. See DESIGN.md, States.
public struct CardMessage {
    public let icon: String
    public let title: String
    public let detail: String
    public let action: String?
    /// For a button that is not what most people want, like Cancel.
    public let isQuiet: Bool

    public init(icon: String, title: String, detail: String, action: String? = nil, isQuiet: Bool = false) {
        self.icon = icon
        self.title = title
        self.detail = detail
        self.action = action
        self.isQuiet = isQuiet
    }
}

public struct CardStateView: View {
    let message: CardMessage
    let accent: Color
    let perform: () -> Void

    public init(_ message: CardMessage, accent: Color, perform: @escaping () -> Void = {}) {
        self.message = message
        self.accent = accent
        self.perform = perform
    }

    public var body: some View {
        HStack(spacing: Space.lg) {
            Image(systemName: message.icon)
                .font(.system(size: 24))
                .foregroundStyle(accent)
                .frame(width: 56, height: 56)
                .background(accent.opacity(0.14), in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Space.xs) {
                Text(message.title)
                    .font(.deckHeadline)
                    .foregroundStyle(Palette.ink.color)
                Text(message.detail)
                    .font(.deckBody)
                    .foregroundStyle(Palette.inkSoft.color)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: Space.sm)
            if let action = message.action {
                Button(action, action: perform)
                    .buttonStyle(PillButtonStyle(prominent: !message.isQuiet))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// The same on Home: an icon, a title, and a line or a button. The rows sit at one height in every widget.
public struct WidgetMessage<Footer: View>: View {
    let icon: String
    let title: String
    let accent: Color
    let footer: Footer

    public init(icon: String, title: String, accent: Color, @ViewBuilder footer: () -> Footer) {
        self.icon = icon
        self.title = title
        self.accent = accent
        self.footer = footer()
    }

    public var body: some View {
        VStack(spacing: Space.sm) {
            Image(systemName: icon).font(.system(size: 20)).foregroundStyle(accent).frame(height: 24).accessibilityHidden(true)
            Text(title).font(.deckTitle).foregroundStyle(Palette.ink.color).lineLimit(1)
            footer
                .font(.deckCaption)
                .foregroundStyle(Palette.inkSoft.color)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .frame(height: 28)
        }
        .frame(maxWidth: .infinity)
    }
}

/// How far something is, along the bottom of a page.
public struct ProgressLine: View {
    let fraction: Double
    let label: String

    public init(_ fraction: Double, label: String) {
        self.fraction = fraction
        self.label = label
    }

    public var body: some View {
        Capsule().fill(Palette.wellStrong)
            .frame(height: 4)
            .overlay(alignment: .leading) {
                GeometryReader { space in
                    Capsule().fill(Palette.highlight.color).frame(width: max(4, space.size.width * fraction))
                }
            }
            .animation(Motion(reduced: false).hover, value: fraction)
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityValue(fraction.formatted(.percent.precision(.fractionLength(0))))
    }
}

/// A still placeholder. It does not shimmer, so nothing moves while you wait.
public struct Placeholder: View {
    let width: CGFloat?
    let height: CGFloat

    public init(width: CGFloat? = nil, height: CGFloat) {
        self.width = width
        self.height = height
    }

    public var body: some View {
        RoundedRectangle(cornerRadius: min(Radius.tile, height / 2), style: .continuous)
            .fill(Palette.well)
            .frame(width: width, height: height)
            .accessibilityHidden(true)
    }
}
