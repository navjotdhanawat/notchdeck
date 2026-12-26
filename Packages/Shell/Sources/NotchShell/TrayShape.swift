import SwiftUI

/// The notch outline: small outward flares where it meets the screen edge, round corners below.
nonisolated struct TrayShape: Shape {
    var flare: CGFloat
    var corner: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { .init(flare, corner) }
        set { flare = newValue.first; corner = newValue.second }
    }

    func path(in rect: CGRect) -> Path {
        var path = edge(in: rect)
        path.closeSubpath()
        return path
    }

    /// Without the line along the top of the display.
    func edge(in rect: CGRect) -> Path {
        let left = rect.minX + flare, right = rect.maxX - flare
        let radius = min(corner, rect.height / 2)
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: left, y: rect.minY + flare), control: CGPoint(x: left, y: rect.minY))
        path.addArc(tangent1End: CGPoint(x: left, y: rect.maxY), tangent2End: CGPoint(x: right, y: rect.maxY), radius: radius)
        path.addArc(tangent1End: CGPoint(x: right, y: rect.maxY), tangent2End: CGPoint(x: right, y: rect.minY), radius: radius)
        path.addLine(to: CGPoint(x: right, y: rect.minY + flare))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY), control: CGPoint(x: right, y: rect.minY))
        return path
    }
}
