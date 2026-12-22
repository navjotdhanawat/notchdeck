import SwiftUI

/// A thick bar you can drag or click. Reports the value when you let go, and with `live`
/// while you drag as well.
public struct SliderBar: View {
    let value: Double
    let label: String
    let spoken: String
    let step: Double
    let live: Bool
    let height: CGFloat
    let change: (Double) -> Void
    @State private var dragged: Double?
    @State private var hovering = false
    @Environment(\.haptics) private var haptics

    /// - Parameters:
    ///   - spoken: the value for VoiceOver.
    ///   - live: whether to report while dragging, not only at the end.
    public init(value: Double, label: String, spoken: String, step: Double, live: Bool = false, height: CGFloat = 6, change: @escaping (Double) -> Void) {
        self.value = value
        self.label = label
        self.spoken = spoken
        self.step = step
        self.live = live
        self.height = height
        self.change = change
    }

    public var body: some View {
        GeometryReader { space in
            let shown = min(max(dragged ?? value, 0), 1)
            Capsule().fill(Palette.wellStrong)
                .overlay(alignment: .leading) { Rectangle().fill(Palette.ink.color).frame(width: space.size.width * shown) }
                .clipShape(.capsule)
                .frame(height: hovering || dragged != nil ? height + 2 : height)
                .frame(maxHeight: .infinity)
                .contentShape(.rect)
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        let next = min(max(drag.location.x / max(space.size.width, 1), 0), 1)
                        if live, dragged != next { change(next) }
                        if next != dragged ?? value, next == 0 || next == 1 { haptics(.end) }
                        dragged = next
                    }
                    .onEnded { _ in
                        if let dragged { change(dragged) }
                        dragged = nil
                    })
        }
        .frame(height: 16)
        .onHover { hovering = $0 }
        .animation(Motion(reduced: false).hover, value: hovering)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(spoken)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: change(min(value + step, 1))
            case .decrement: change(max(value - step, 0))
            @unknown default: break
            }
        }
    }
}
