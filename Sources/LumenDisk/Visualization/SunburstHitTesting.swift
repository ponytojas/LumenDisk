import CoreGraphics

enum SunburstHitTesting {
    nonisolated static func segment(
        at location: CGPoint,
        chartSize: CGSize,
        segments: [SunburstSegment]
    ) -> SunburstSegment? {
        guard chartSize.width > 0, chartSize.height > 0 else { return nil }

        let center = CGPoint(x: chartSize.width / 2, y: chartSize.height / 2)
        let deltaX = location.x - center.x
        let deltaY = location.y - center.y
        let chartRadius = min(chartSize.width, chartSize.height) / 2
        let radiusRatio = hypot(deltaX, deltaY) / chartRadius
        guard let depth = depth(forRadiusRatio: radiusRatio) else { return nil }

        var degrees = atan2(deltaY, deltaX) * 180 / .pi
        if degrees < -90 {
            degrees += 360
        }

        return segments.first { segment in
            guard segment.depth == depth else { return false }
            let gap = SunburstGeometry.gapDegrees(forSweep: segment.sweepDegrees)
            return degrees >= segment.startDegrees + gap / 2
                && degrees <= segment.endDegrees - gap / 2
        }
    }

    nonisolated private static func depth(forRadiusRatio ratio: Double) -> Int? {
        for depth in 0...2 {
            let radii = SunburstGeometry.radii(forDepth: depth)
            if ratio >= radii.inner && ratio <= radii.outer {
                return depth
            }
        }
        return nil
    }
}
