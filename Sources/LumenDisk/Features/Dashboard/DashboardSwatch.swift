import SwiftUI

/// The key to one part of the disk's bar, shown beside its figure.
struct DashboardSwatch: View {
    enum Kind {
        case used
        case purgeable
        case empty
    }

    let kind: Kind
    let tint: Color

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 2.5)

        Group {
            switch kind {
            case .used:
                shape.fill(tint)
            case .purgeable:
                HatchFill(spacing: 3.5, lineWidth: 1.2)
                    .foregroundStyle(tint)
                    .clipShape(shape)
            case .empty:
                shape.fill(.quaternary)
            }
        }
        .frame(width: 9, height: 9)
        .accessibilityHidden(true)
    }
}
