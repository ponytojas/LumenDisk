import SwiftUI

/// A thin proportional bar: how much of something is used.
struct CapacityBar: View {
    let fraction: Double
    var tint: Color = .accentColor
    var height: Double = 6

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(.quaternary)
                Capsule()
                    .fill(tint)
                    .frame(width: max(height, proxy.size.width * min(1, max(0, fraction))))
            }
        }
        .motion(AppMotion.draw, value: fraction)
        .frame(height: height)
        .accessibilityHidden(true)
    }
}
