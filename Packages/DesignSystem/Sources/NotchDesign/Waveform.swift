import AppKit
import SwiftUI

/// Small bars that move while something plays. Core Animation runs them in the window server,
/// so they cost this app nothing. They hold still when paused and with Reduce Motion.
public struct Waveform: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let color: Swatch
    let playing: Bool

    public init(color: Swatch, playing: Bool) {
        self.color = color
        self.playing = playing
    }

    public var body: some View {
        Bars(color: color, moving: playing && !reduceMotion)
            .frame(width: 18, height: 14)
            .accessibilityHidden(true)
    }
}

private struct Bars: NSViewRepresentable {
    let color: Swatch
    let moving: Bool

    func makeNSView(context: Context) -> BarsView { BarsView() }
    func updateNSView(_ view: BarsView, context: Context) { view.update(color: color, moving: moving) }
}

final class BarsView: NSView {
    private static let heights: [CGFloat] = [0.45, 0.8, 1, 0.65, 0.4]
    private var bars: [CALayer] = []
    private var moving: Bool?

    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: 18, height: 14))
        wantsLayer = true
        for index in Self.heights.indices {
            let bar = CALayer()
            bar.frame = CGRect(x: CGFloat(index) * 4, y: 0, width: 2, height: 14)
            bar.cornerRadius = 1
            layer?.addSublayer(bar)
            bars.append(bar)
        }
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    func update(color: Swatch, moving: Bool) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for bar in bars { bar.backgroundColor = NSColor(color.color).cgColor }
        CATransaction.commit()
        guard moving != self.moving else { return }
        self.moving = moving
        for (index, bar) in bars.enumerated() {
            bar.removeAllAnimations()
            let rest = moving ? Self.heights[index] : 0.2
            bar.transform = CATransform3DMakeScale(1, rest, 1)
            guard moving else { continue }
            let move = CABasicAnimation(keyPath: "transform.scale.y")
            move.fromValue = rest
            move.toValue = 1.15 - rest
            move.duration = 0.42 + 0.07 * Double((index * 3) % 5)
            move.autoreverses = true
            move.repeatCount = .infinity
            move.isRemovedOnCompletion = false
            move.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            bar.add(move, forKey: "wave")
        }
    }
}
