import SwiftUI

/// How far a piece of work has got, drawn like the app's other bars. With no
/// fraction, a part of it travels along the track to say that work is going on.
struct ProgressBar: View {
    /// From 0 to 1, or `nil` while there is nothing to measure against.
    let fraction: Double?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let height: Double = 4
    /// Seconds the travelling part takes to cross the track.
    private static let period: Double = 1.4

    var body: some View {
        TimelineView(.animation(paused: fraction != nil || reduceMotion)) { timeline in
            GeometryReader { proxy in
                let width = proxy.size.width

                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(.quaternary)
                    if let fraction {
                        Capsule()
                            .fill(.primary)
                            .frame(width: max(Self.height, width * min(1, max(0, fraction))))
                    } else if !reduceMotion {
                        let phase = timeline.date.timeIntervalSinceReferenceDate
                            .truncatingRemainder(dividingBy: Self.period) / Self.period
                        let partWidth = width * 0.3
                        Capsule()
                            .fill(.primary)
                            .frame(width: partWidth)
                            .offset(x: (width + partWidth) * phase - partWidth)
                    }
                }
                .clipShape(Capsule())
            }
        }
        .frame(height: Self.height)
        .accessibilityElement()
        .accessibilityLabel("Progress")
        .accessibilityValue(fraction.map { Text($0, format: .percent.precision(.fractionLength(0))) } ?? Text(""))
    }
}
