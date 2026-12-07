import SwiftUI

/// A part of the overview: a title, and a grouped box like the ones of the other
/// screens. What goes in the box sets its own insets, so rows can reach its edges.
struct DashboardSection<Accessory: View, Content: View>: View {
    let title: String
    @ViewBuilder let accessory: Accessory
    @ViewBuilder let content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: AppTheme.cornerRadius)

        VStack(alignment: .leading, spacing: AppTheme.itemSpacing) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: AppTheme.itemSpacing)
                accessory
            }

            VStack(alignment: .leading, spacing: 0) {
                content
            }
            // Sections side by side take the height of the taller one.
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color(nsColor: .controlBackgroundColor))
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(.separator)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

extension DashboardSection where Accessory == EmptyView {
    init(title: String, @ViewBuilder content: () -> Content) {
        self.init(title: title, accessory: { EmptyView() }, content: content)
    }
}
