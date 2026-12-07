import SwiftUI

/// Draws every slice in one pass. A folder can produce several hundred slices, and one
/// view per slice made each pointer movement re-evaluate all of them.
struct SunburstCanvas: View, @preconcurrency Animatable {
    let segments: [SunburstSegment]
    let highlightedSegment: SunburstSegment?
    var transition: SunburstTransition?
    /// Advances by one for each transition; SwiftUI interpolates it frame by frame.
    var phase: Double = 0

    var animatableData: Double {
        get { phase }
        set { phase = newValue }
    }

    var body: some View {
        Canvas { context, size in
            let progress = transitionProgress
            if let transition, progress < 1 {
                draw(transition, progress: progress, in: &context, size: size)
            } else {
                drawSettled(in: &context, size: size)
            }
        }
    }

    private var transitionProgress: Double {
        guard let transition else { return 1 }
        return min(1, max(0, phase - transition.startPhase))
    }

    // MARK: - Settled

    private func drawSettled(in context: inout GraphicsContext, size: CGSize) {
        let rect = CGRect(origin: .zero, size: size)
        for segment in segments {
            let path = SunburstSegmentShape(segment).path(in: rect)
            context.opacity = isDimmed(segment) ? 0.3 : 1
            context.fill(path, with: .color(color(for: segment)))
            if segment.id == highlightedSegment?.id {
                context.fill(path, with: .color(.white.opacity(0.22)))
            }
        }

        context.opacity = 1
        for segment in segments where segment.depth < 2 && !isDimmed(segment) {
            drawLabel(for: segment, in: &context, size: size)
        }
    }

    private func isDimmed(_ segment: SunburstSegment) -> Bool {
        highlightedSegment.map { !segment.isRelated(to: $0) } ?? false
    }

    // MARK: - In transition

    private func draw(
        _ transition: SunburstTransition,
        progress: Double,
        in context: inout GraphicsContext,
        size: CGSize
    ) {
        switch transition.kind {
        case .appear:
            // The rings open clockwise from twelve o'clock.
            for segment in segments {
                let radii = SunburstGeometry.radii(forDepth: segment.depth)
                fill(
                    segment,
                    frame: SunburstTransition.Frame(
                        startDegrees: -90 + (segment.startDegrees + 90) * progress,
                        endDegrees: -90 + (segment.endDegrees + 90) * progress,
                        innerRadiusRatio: radii.inner,
                        outerRadiusRatio: radii.outer,
                        opacity: progress
                    ),
                    in: &context,
                    size: size
                )
            }

        case let .zoomIn(slot):
            // The enclosing folder's map fades while the opened folder's grows out of
            // the slice it had there.
            drawStill(transition.outgoing, opacity: 1 - min(1, progress * 2.5), in: &context, size: size)
            for segment in segments {
                fill(
                    segment,
                    frame: SunburstTransition.frame(of: segment, in: slot, amount: progress),
                    in: &context,
                    size: size
                )
            }

        case let .zoomOut(slot):
            // The reverse: the folder being left shrinks into its slice, then dissolves
            // into the enclosing folder's map.
            drawStill(segments, opacity: min(1, progress / 0.6), in: &context, size: size)
            let dissolve = 1 - max(0, (progress - 0.7) / 0.3)
            for segment in transition.outgoing {
                var frame = SunburstTransition.frame(of: segment, in: slot, amount: 1 - progress)
                frame.opacity *= dissolve
                fill(segment, frame: frame, in: &context, size: size)
            }

        case .crossFade:
            drawStill(transition.outgoing, opacity: 1 - progress, in: &context, size: size)
            drawStill(segments, opacity: progress, in: &context, size: size)
        }

        // Labels belong to the map being arrived at; bring them in at the end.
        context.opacity = max(0, (progress - 0.75) / 0.25)
        for segment in segments where segment.depth < 2 {
            drawLabel(for: segment, in: &context, size: size)
        }
        context.opacity = 1
    }

    private func drawStill(
        _ segments: [SunburstSegment],
        opacity: Double,
        in context: inout GraphicsContext,
        size: CGSize
    ) {
        guard opacity > 0 else { return }
        let rect = CGRect(origin: .zero, size: size)
        context.opacity = opacity
        for segment in segments {
            context.fill(SunburstSegmentShape(segment).path(in: rect), with: .color(color(for: segment)))
        }
    }

    private func fill(
        _ segment: SunburstSegment,
        frame: SunburstTransition.Frame,
        in context: inout GraphicsContext,
        size: CGSize
    ) {
        guard frame.opacity > 0 else { return }
        let shape = SunburstSegmentShape(
            startDegrees: frame.startDegrees,
            endDegrees: frame.endDegrees,
            innerRadiusRatio: frame.innerRadiusRatio,
            outerRadiusRatio: frame.outerRadiusRatio
        )
        context.opacity = frame.opacity
        context.fill(
            shape.path(in: CGRect(origin: .zero, size: size)),
            with: .color(color(for: segment))
        )
    }

    // MARK: - Appearance

    private func color(for segment: SunburstSegment) -> Color {
        // Rings fade outwards; siblings alternate slightly so neighbours stay distinct.
        let ringOpacity = [1, 0.64, 0.4][min(segment.depth, 2)]
        if segment.isAggregate {
            return AppTheme.aggregateColor.opacity(ringOpacity * 0.5)
        }
        let siblingShift = segment.depth == 0 ? 0 : Double(segment.siblingIndex % 2) * 0.1
        return AppTheme.visualizationColor(at: segment.colorIndex)
            .opacity(ringOpacity - siblingShift)
    }

    private func drawLabel(
        for segment: SunburstSegment,
        in context: inout GraphicsContext,
        size: CGSize
    ) {
        let radii = SunburstGeometry.radii(forDepth: segment.depth)
        let chartRadius = min(size.width, size.height) / 2
        let middleRadius = chartRadius * (radii.inner + radii.outer) / 2
        let ringThickness = chartRadius * (radii.outer - radii.inner)
        let arcLength = segment.sweepDegrees * .pi / 180 * middleRadius
        guard ringThickness >= 18, arcLength >= 44 else { return }

        // Labels follow the ring, so the room they have is the length of the arc.
        let characterWidth = 6.4
        let capacity = Int((arcLength - 12) / characterWidth)
        guard capacity >= 4 else { return }
        let title = segment.title.count <= capacity
            ? segment.title
            : segment.title.prefix(capacity - 1) + "…"

        let text = Text(title)
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(segment.depth == 0 && !segment.isAggregate ? .white : .primary)
        let angle = segment.middleDegrees * .pi / 180
        let tangent = segment.middleDegrees + 90
        let isUpsideDown = tangent > 90 && tangent < 270

        var labelContext = context
        labelContext.translateBy(
            x: size.width / 2 + middleRadius * cos(angle),
            y: size.height / 2 + middleRadius * sin(angle)
        )
        labelContext.rotate(by: .degrees(isUpsideDown ? tangent + 180 : tangent))
        labelContext.draw(text, at: .zero, anchor: .center)
    }
}
