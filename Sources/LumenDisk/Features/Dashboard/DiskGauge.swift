import SwiftUI

/// The disk as a bar: solid for what is used, striped for what macOS would give
/// back, and the track for the rest.
struct DiskGauge: View {
    let usedFraction: Double
    let purgeableFraction: Double
    let tint: Color
    /// From 0 to 1, how much of the bar has been drawn; animated when it appears.
    var progress = 1.0

    private static let height: Double = 22

    var body: some View {
        GeometryReader { proxy in
            let used = proxy.size.width * min(1, max(0, usedFraction)) * progress
            let purgeable = proxy.size.width * min(1 - usedFraction, max(0, purgeableFraction)) * progress

            // A point of the track shows between the parts, as in the system's own bars.
            HStack(spacing: 1) {
                Rectangle()
                    .fill(tint)
                    .frame(width: used)
                HatchFill()
                    .foregroundStyle(tint)
                    .frame(width: purgeable)
                Spacer(minLength: 0)
            }
        }
        .frame(height: Self.height)
        .background(.quaternary)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .accessibilityHidden(true)
    }
}
