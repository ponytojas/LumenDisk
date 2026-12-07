import SwiftUI

struct BreadcrumbView: View {
    let titles: [String]
    let navigate: (Int) -> Void

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: AppTheme.compactSpacing) {
                ForEach(titles.indices, id: \.self) { index in
                    if index > 0 {
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.tertiary)
                            .accessibilityHidden(true)
                    }

                    Button(titles[index]) {
                        navigate(index)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(index == titles.indices.last ? .primary : .secondary)
                    .disabled(index == titles.indices.last)
                }
            }
            .font(.subheadline)
        }
        .scrollIndicators(.hidden)
    }
}
