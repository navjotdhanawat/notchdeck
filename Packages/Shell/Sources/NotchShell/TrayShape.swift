import SwiftUI

/// The notch outline: small outward flares where it meets the screen edge, round corners below.
/// With `flare` at 0 and `topCorner` above 0 it is the floating pill.
nonisolated struct TrayShape: Shape {
    var flare: CGFloat
    var topCorner: CGFloat
    var corner: CGFloat

    var animatableData: AnimatablePair<CGFloat, AnimatablePair<CGFloat, CGFloat>> {
        get { .init(flare, .init(topCorner, corner)) }
        set { flare = newValue.first; topCorner = newValue.second.first; corner = newValue.second.second }
    }

    func path(in rect: CGRect) -> Path {
        let left = rect.minX + flare, right = rect.maxX - flare
        let bottomRadius = min(corner, rect.height / 2)
        let topRadius = min(topCorner, rect.height / 2)
        var path = Path()
        if topRadius > 0 {
            path.move(to: CGPoint(x: left + topRadius, y: rect.minY))
            path.addArc(tangent1End: CGPoint(x: left, y: rect.minY),
                        tangent2End: CGPoint(x: left, y: rect.maxY), radius: topRadius)
        } else {
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addQuadCurve(to: CGPoint(x: left, y: rect.minY + flare),
                              control: CGPoint(x: left, y: rect.minY))
        }
        path.addArc(tangent1End: CGPoint(x: left, y: rect.maxY),
                    tangent2End: CGPoint(x: right, y: rect.maxY), radius: bottomRadius)
        path.addArc(tangent1End: CGPoint(x: right, y: rect.maxY),
                    tangent2End: CGPoint(x: right, y: rect.minY), radius: bottomRadius)
        if topRadius > 0 {
            path.addArc(tangent1End: CGPoint(x: right, y: rect.minY),
                        tangent2End: CGPoint(x: left, y: rect.minY), radius: topRadius)
        } else {
            path.addLine(to: CGPoint(x: right, y: rect.minY + flare))
            path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY),
                              control: CGPoint(x: right, y: rect.minY))
        }
        path.closeSubpath()
        return path
    }
}
