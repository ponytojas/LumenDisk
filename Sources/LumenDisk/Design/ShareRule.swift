import SwiftUI

/// The separator under a row that doubles as a bar: its heavy part is the row's share
/// of whatever the list adds up to.
struct ShareRule: View {
    /// From 0 to 1, or `nil` for a plain separator.
    var fraction: Double?
    /// Whether the thin line the bar sits on is drawn.
    var showsSeparator = true
    /// Whether the bar draws itself from nothing when it appears. For the few rows of
    /// a page, not for a long list, where it would start again with every scroll.
    var growsIn = false

    @State private var isDrawn = false

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .bottomLeading) {
                if showsSeparator {
                    Rectangle()
                        .fill(.separator)
                        .frame(height: 1)
                }
                if let fraction {
                    Capsule()
                        .fill(.primary)
                        .frame(
                            width: max(3, proxy.size.width * min(1, max(0, fraction)) * (growsIn && !isDrawn ? 0 : 1)),
                            height: 3
                        )
                }
            }
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .frame(height: 3)
        .motion(AppMotion.draw, value: fraction)
        .motion(AppMotion.draw, value: isDrawn)
        .onAppear {
            isDrawn = true
        }
        .accessibilityHidden(true)
    }
}
