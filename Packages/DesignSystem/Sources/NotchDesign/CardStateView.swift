import SwiftUI

/// What a card shows instead of its content. See DESIGN.md, States.
public struct CardMessage {
    public let icon: String
    public let title: String
    public let detail: String
    public let action: String?

    public init(icon: String, title: String, detail: String, action: String? = nil) {
        self.icon = icon
        self.title = title
        self.detail = detail
        self.action = action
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
                    .buttonStyle(PillButtonStyle())
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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
