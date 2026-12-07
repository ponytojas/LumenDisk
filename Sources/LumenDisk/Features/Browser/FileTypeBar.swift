import SwiftUI

/// A folder's size split by kind of file: one proportional bar and a legend for the
/// kinds that take most of it.
struct FileTypeBar: View {
    let shares: [FileTypeShare]

    private var totalByteCount: Int64 {
        max(1, shares.reduce(0) { $0 + $1.byteCount })
    }

    var body: some View {
        VStack(spacing: 6) {
            GeometryReader { proxy in
                HStack(spacing: 1) {
                    ForEach(shares) { share in
                        Rectangle()
                            .fill(AppTheme.color(for: share.category))
                            .frame(width: max(1, proxy.size.width * fraction(of: share) - 1))
                            .help(description(of: share))
                    }
                }
            }
            .frame(height: 8)
            .clipShape(.capsule)

            HStack(spacing: AppTheme.contentSpacing) {
                ForEach(shares.prefix(4)) { share in
                    HStack(spacing: 4) {
                        Circle()
                            .fill(AppTheme.color(for: share.category))
                            .frame(width: 7, height: 7)
                        Text(share.category.title)
                        Text(fraction(of: share), format: .percent.precision(.fractionLength(0)))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    .help(description(of: share))
                }
            }
            .font(.caption)
            .lineLimit(1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("By kind of file")
        .accessibilityValue(shares.prefix(4).map(description).joined(separator: ", "))
    }

    private func fraction(of share: FileTypeShare) -> Double {
        Double(share.byteCount) / Double(totalByteCount)
    }

    private func description(of share: FileTypeShare) -> String {
        "\(share.category.title): \(share.byteCount.formatted(.byteCount(style: .file)))"
    }
}
