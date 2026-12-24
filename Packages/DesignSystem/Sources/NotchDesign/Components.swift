import SwiftUI

public extension View {
    /// A row, tile or field on the deck.
    func well(strong: Bool = false, radius: CGFloat = Radius.tile) -> some View {
        background(strong ? Palette.wellStrong : Palette.well,
                   in: RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

/// Black at the top, glass at the bottom. Solid black with Reduce Transparency, and while it moves: glass is
/// costly to draw at a new size in every frame.
public struct DeckSurface<Outline: Shape>: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    let outline: Outline
    let glass: Bool

    public init(_ outline: Outline, glass: Bool) {
        self.outline = outline
        self.glass = glass
    }

    public var body: some View {
        let clear = glass && !reduceTransparency
        ZStack {
            if clear {
                ZStack {
                    Color.clear.glassEffect(.regular, in: outline)
                    outline.fill(LinearGradient(stops: [
                        .init(color: .black, location: 0),
                        .init(color: .black, location: 0.45),
                        .init(color: .black.opacity(Palette.glassFloor), location: 0.90),
                        .init(color: .black.opacity(Palette.glassEdge), location: 1),
                    ], startPoint: .top, endPoint: .bottom))
                    outline.stroke(LinearGradient(
                        colors: [.clear, Palette.ink.color.opacity(contrast == .increased ? 0.7 : 0.22)],
                        startPoint: .center, endPoint: .bottom))
                }
                .transition(.identity)
            }
            // Always there, so the deck is one shape that grows. It clears slowly and comes back at once.
            outline.fill(.black)
                .animation(clear ? Motion.clearing : nil) { $0.opacity(clear ? 0 : 1) }
        }
    }
}

/// Even, dark glass for the page pill. Solid black with Reduce Transparency.
public struct GlassPill: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    public init() {}

    public var body: some View {
        ZStack {
            if !reduceTransparency { Color.clear.glassEffect(.regular, in: Capsule()) }
            Capsule().fill(.black.opacity(reduceTransparency ? 1 : Palette.glassFloor))
            Capsule().strokeBorder(Palette.ink.color.opacity(0.18))
        }
    }
}

/// A round, icon-only button. The label is also the tooltip.
public struct RoundButton: View {
    let label: String
    let icon: String
    let on: Bool
    let action: () -> Void
    @State private var hovering = false

    public init(_ label: String, icon: String, on: Bool = false, action: @escaping () -> Void) {
        self.label = label
        self.icon = icon
        self.on = on
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle((on ? Palette.inkOnAccent : Palette.ink).color)
                .frame(width: 24, height: 24)
                .background(on ? Palette.highlight.color : (hovering ? Palette.wellStrong : Palette.well), in: Circle())
                .contentShape(.circle)
        }
        .buttonStyle(PressButtonStyle())
        .onHover { hovering = $0 }
        .animation(Motion(reduced: false).hover, value: hovering)
        .accessibilityLabel(label)
        .accessibilityAddTraits(on ? .isSelected : [])
        .help(label)
    }
}

/// A large, bare transport control.
public struct GlyphButton: View {
    let label: String
    let icon: String
    let size: CGFloat
    let soft: Bool
    let action: () -> Void
    @State private var hovering = false

    public init(_ label: String, icon: String, size: CGFloat, soft: Bool = false, action: @escaping () -> Void) {
        self.label = label
        self.icon = icon
        self.size = size
        self.soft = soft
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: size))
                .foregroundStyle((soft && !hovering ? Palette.inkSoft : Palette.ink).color)
                .frame(width: 32, height: 32)
                .background(hovering ? Palette.well : .clear, in: Circle())
                .contentShape(.circle)
        }
        .buttonStyle(PressButtonStyle())
        .onHover { hovering = $0 }
        .animation(Motion(reduced: false).hover, value: hovering)
        .accessibilityLabel(label)
        .help(label)
    }
}

/// The main button, and a quiet one to go beside it.
public struct PillButtonStyle: ButtonStyle {
    let prominent: Bool
    public init(prominent: Bool = true) { self.prominent = prominent }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.deckCaptionStrong)
            .foregroundStyle((prominent ? Palette.inkOnAccent : Palette.ink).color)
            .padding(.horizontal, Space.md)
            .frame(height: 24)
            .background(prominent ? Palette.highlight.color : Palette.well, in: Capsule())
            .modifier(PressEffect(isPressed: configuration.isPressed, scale: 0.90))
            .contentShape(.capsule)
    }
}

/// For a button that draws itself. It gives under the pointer and springs back.
public struct PressButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    let scale: CGFloat
    /// - Parameter scale: closer to 1 for large buttons, or their edges travel too far.
    public init(scale: CGFloat = 0.80) { self.scale = scale }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(isEnabled ? 1 : 0.4)
            .modifier(PressEffect(isPressed: configuration.isPressed, scale: scale))
            // The full size, or a click on the very edge would miss the button that just got smaller.
            .contentShape(.rect)
    }
}

/// With Reduce Motion it only dims.
private struct PressEffect: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isPressed: Bool
    let scale: CGFloat

    func body(content: Content) -> some View {
        content
            .opacity(isPressed ? 0.75 : 1)
            .animation(Motion(reduced: reduceMotion).press) { $0.scaleEffect(isPressed && !reduceMotion ? scale : 1) }
    }
}
