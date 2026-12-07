import SwiftUI

struct SunburstSegmentShape: Shape {
    let startDegrees: Double
    let endDegrees: Double
    let innerRadiusRatio: Double
    let outerRadiusRatio: Double

    init(
        startDegrees: Double,
        endDegrees: Double,
        innerRadiusRatio: Double,
        outerRadiusRatio: Double
    ) {
        self.startDegrees = startDegrees
        self.endDegrees = endDegrees
        self.innerRadiusRatio = innerRadiusRatio
        self.outerRadiusRatio = outerRadiusRatio
    }

    init(_ segment: SunburstSegment) {
        let radii = SunburstGeometry.radii(forDepth: segment.depth)
        startDegrees = segment.startDegrees
        endDegrees = segment.endDegrees
        innerRadiusRatio = radii.inner
        outerRadiusRatio = radii.outer
    }

    func path(in rect: CGRect) -> Path {
        let sweep = max(0, endDegrees - startDegrees)
        let gap = SunburstGeometry.gapDegrees(forSweep: sweep)
        let start = Angle(degrees: startDegrees + gap / 2)
        let end = Angle(degrees: endDegrees - gap / 2)
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2
        let innerRadius = radius * innerRadiusRatio
        let outerRadius = radius * outerRadiusRatio

        return Path { path in
            path.addArc(
                center: center,
                radius: outerRadius,
                startAngle: start,
                endAngle: end,
                clockwise: false
            )
            path.addLine(
                to: CGPoint(
                    x: center.x + innerRadius * cos(end.radians),
                    y: center.y + innerRadius * sin(end.radians)
                )
            )
            path.addArc(
                center: center,
                radius: innerRadius,
                startAngle: end,
                endAngle: start,
                clockwise: true
            )
            path.closeSubpath()
        }
    }
}
