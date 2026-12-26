import AppKit
import NotchCore
import NotchDesign

/// Draws the light behind the closed notch. Core Animation runs it in the window server, so it costs this
/// app nothing. With Reduce Motion it is there and holds still.
final class LightView: NSView {
    /// What is drawn now, for the self-test.
    private(set) var light: NotchLight?
    private var drawn: CALayer?

    init() {
        super.init(frame: .zero)
        wantsLayer = true
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    /// Top down, like the outline of the deck.
    override var isFlipped: Bool { true }

    /// - Parameter notch: the size of the closed notch, with its flares, at the top center.
    func show(_ light: NotchLight?, notch: CGSize, shape: TrayShape, moves: Bool) {
        self.light = light
        let old = drawn
        drawn = light.map { light in
            let next = CALayer()
            next.frame = bounds
            let rect = CGRect(x: (bounds.width - notch.width) / 2, y: 0, width: notch.width, height: notch.height)
            let tone = LightTone(light.mood)
            switch light.effect {
            case .aurora: aurora(in: next, rect, tone, moves)
            case .trace: trace(in: next, shape.edge(in: rect).cgPath, tone, moves)
            case .ripple: ripple(in: next, shape.edge(in: rect).cgPath, rect, tone, moves)
            case .screenEdge: screenEdge(in: next, tone, moves)
            }
            layer?.addSublayer(next)
            next.add(fade(from: 0, to: 1), forKey: "fade")
            return next
        }
        guard let old else { return }
        CATransaction.begin()
        CATransaction.setCompletionBlock { old.removeFromSuperlayer() }
        old.opacity = 0
        old.add(fade(from: 1, to: 0), forKey: "fade")
        CATransaction.commit()
    }

    // MARK: Effects

    private func aurora(in parent: CALayer, _ notch: CGRect, _ tone: LightTone, _ moves: Bool) {
        func blob(_ color: Swatch, width: CGFloat, height: CGFloat, x: CGFloat) -> CALayer {
            let blob = CAGradientLayer()
            blob.type = .radial
            blob.startPoint = CGPoint(x: 0.5, y: 0.5)
            blob.endPoint = CGPoint(x: 1, y: 1)
            blob.colors = [color.cg(0.95), color.cg(0.55), color.cg(0.16), color.cg(0)]
            blob.locations = [0, 0.45, 0.75, 1]
            blob.bounds = CGRect(x: 0, y: 0, width: width, height: height)
            blob.position = CGPoint(x: notch.midX + x, y: notch.maxY * 0.4)
            parent.addSublayer(blob)
            return blob
        }
        let wide = blob(tone.main, width: notch.width + 130, height: notch.height * 2 + 60, x: 0)
        let side = blob(tone.second, width: notch.width * 0.8, height: notch.height * 2 + 36, x: 0)
        guard moves else { return }
        wide.add(swing("transform.scale", from: 0.86, to: 1.04, tone.period), forKey: "breathe")
        wide.add(swing("opacity", from: 0.65, to: 1, tone.period), forKey: "glow")
        side.add(swing("transform.translation.x", from: -notch.width * 0.38, to: notch.width * 0.38, tone.period * 1.4), forKey: "drift")
    }

    private func trace(in parent: CALayer, _ edge: CGPath, _ tone: LightTone, _ moves: Bool) {
        let still = line(edge, tone.main, width: 4, glow: 6)
        still.opacity = moves ? 0.5 : 1
        parent.addSublayer(still)
        guard moves else { return }
        // Shorter ones on top of longer ones, so the light fades out behind its head.
        let tails: [(length: CGFloat, opacity: Float, white: Double)] = [(0.36, 0.35, 0), (0.25, 0.45, 0.2), (0.14, 0.6, 0.4), (0.06, 1, 0.7)]
        for tail in tails {
            let runner = line(edge, tone.main.mixed(with: Palette.ink, amount: tail.white), width: 6, glow: 8)
            runner.opacity = tail.opacity
            parent.addSublayer(runner)
            // Runs off one end before it comes in at the other.
            let end = CABasicAnimation(keyPath: "strokeEnd"), start = CABasicAnimation(keyPath: "strokeStart")
            end.fromValue = 0; end.toValue = 1 + tails[0].length
            start.fromValue = -tail.length; start.toValue = 1 + tails[0].length - tail.length
            for animation in [end, start] {
                animation.timingFunction = CAMediaTimingFunction(name: .linear)
                repeatForever(animation, tone.period)
                runner.add(animation, forKey: animation.keyPath)
            }
        }
    }

    private func ripple(in parent: CALayer, _ edge: CGPath, _ notch: CGRect, _ tone: LightTone, _ moves: Bool) {
        let rings = 3
        for index in 0..<rings {
            let ring = line(edge, index == 1 ? tone.second : tone.main, width: 2.5, glow: 4)
            // Grows from the middle of the top edge, where the camera is.
            ring.frame = parent.bounds
            ring.anchorPoint = CGPoint(x: 0.5, y: 0)
            ring.position = CGPoint(x: parent.bounds.midX, y: 0)
            parent.addSublayer(ring)
            let wide = 1 + 110 / notch.width, high = 1 + 48 / notch.height
            guard moves else {
                let share = CGFloat(index) / CGFloat(rings)
                ring.transform = CATransform3DMakeScale(1 + (wide - 1) * share, 1 + (high - 1) * share, 1)
                ring.opacity = 1 - 0.3 * Float(index)
                continue
            }
            let grow = CABasicAnimation(keyPath: "transform"), fade = CABasicAnimation(keyPath: "opacity")
            grow.fromValue = CATransform3DIdentity
            grow.toValue = CATransform3DMakeScale(wide, high, 1)
            fade.fromValue = 1; fade.toValue = 0
            ring.opacity = 0
            for animation in [grow, fade] {
                animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
                animation.timeOffset = tone.period * 1.4 * Double(index) / Double(rings)
                repeatForever(animation, tone.period * 1.4)
                ring.add(animation, forKey: animation.keyPath)
            }
        }
    }

    private func screenEdge(in parent: CALayer, _ tone: LightTone, _ moves: Bool) {
        let area = parent.bounds, depth: CGFloat = 44
        let sides: [(CGRect, CGPoint, CGPoint, Swatch)] = [
            (CGRect(x: 0, y: 0, width: area.width, height: depth), CGPoint(x: 0.5, y: 0), CGPoint(x: 0.5, y: 1), tone.main),
            (CGRect(x: 0, y: area.height - depth, width: area.width, height: depth), CGPoint(x: 0.5, y: 1), CGPoint(x: 0.5, y: 0), tone.second),
            (CGRect(x: 0, y: 0, width: depth, height: area.height), CGPoint(x: 0, y: 0.5), CGPoint(x: 1, y: 0.5), tone.main),
            (CGRect(x: area.width - depth, y: 0, width: depth, height: area.height), CGPoint(x: 1, y: 0.5), CGPoint(x: 0, y: 0.5), tone.second),
        ]
        for (index, side) in sides.enumerated() {
            let glow = CAGradientLayer()
            glow.frame = side.0
            glow.startPoint = side.1
            glow.endPoint = side.2
            glow.colors = [side.3.cg(0.85), side.3.cg(0.3), side.3.cg(0)]
            glow.locations = [0, 0.35, 1]
            parent.addSublayer(glow)
            if moves { glow.add(swing("opacity", from: 0.45, to: 1, tone.period * (index < 2 ? 1 : 1.3)), forKey: "glow") }
        }
    }

    // MARK: Parts

    private func line(_ path: CGPath, _ color: Swatch, width: CGFloat, glow: CGFloat) -> CAShapeLayer {
        let line = CAShapeLayer()
        line.path = path
        line.fillColor = nil
        line.strokeColor = color.cg(1)
        line.lineWidth = width
        line.lineCap = .round
        line.shadowColor = color.cg(1)
        line.shadowOpacity = 1
        line.shadowRadius = glow
        line.shadowOffset = .zero
        return line
    }

    private func swing(_ key: String, from: CGFloat, to: CGFloat, _ period: Double) -> CABasicAnimation {
        let animation = CABasicAnimation(keyPath: key)
        animation.fromValue = from
        animation.toValue = to
        animation.autoreverses = true
        animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        repeatForever(animation, period)
        return animation
    }

    private func repeatForever(_ animation: CABasicAnimation, _ period: Double) {
        animation.duration = period
        animation.repeatCount = .infinity
        animation.isRemovedOnCompletion = false
    }

    private func fade(from: Float, to: Float) -> CABasicAnimation {
        let animation = CABasicAnimation(keyPath: "opacity")
        animation.fromValue = from
        animation.toValue = to
        animation.duration = Motion.lightFade
        return animation
    }
}

/// The colors and the pace of each mood.
struct LightTone {
    let main: Swatch, second: Swatch
    /// One breath or one round, in seconds.
    let period: Double

    init(_ mood: LightMood) {
        (main, second, period) = switch mood {
        case .listening: (Accent.blue, Accent.lilac, 1.6)
        case .thinking: (Accent.lilac, Accent.blue, 2.4)
        case .working: (Accent.teal, Accent.blue, 3.0)
        case .asking: (Accent.amber, Accent.coral, 1.2)
        case .done: (Accent.green, Accent.teal, 3.0)
        case .failed: (Accent.coral, Accent.amber, 3.0)
        }
    }
}

private extension Swatch {
    func cg(_ opacity: Double) -> CGColor { CGColor(srgbRed: red, green: green, blue: blue, alpha: opacity) }
}
