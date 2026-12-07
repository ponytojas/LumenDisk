import SwiftUI

enum AppTheme {
    static let cornerRadius: Double = 10
    static let compactSpacing: Double = 4
    static let itemSpacing: Double = 8
    static let contentSpacing: Double = 12
    static let sectionSpacing: Double = 16
    static let outerPadding: Double = 20

    /// The numbers a screen is about, larger than any text style goes.
    static func figure(_ size: Double) -> Font {
        .system(size: size, weight: .bold)
    }

    /// A size as the number and its unit, to set them at different sizes.
    static func split(_ byteCount: Int64) -> (number: String, unit: String) {
        guard byteCount != 0 else { return ("0", "KB") }
        let words = byteCount.formatted(.byteCount(style: .file)).split(whereSeparator: \.isWhitespace)
        guard words.count == 2 else { return (words.joined(separator: " "), "") }
        return (String(words[0]), String(words[1]))
    }

    /// Ordered so neighbouring slices contrast, and dark enough to carry white labels.
    static let visualizationColors: [Color] = [
        Color(red: 0.23, green: 0.51, blue: 0.96),
        Color(red: 0.55, green: 0.36, blue: 0.96),
        Color(red: 0.93, green: 0.28, blue: 0.60),
        Color(red: 0.98, green: 0.45, blue: 0.09),
        Color(red: 0.85, green: 0.60, blue: 0.02),
        Color(red: 0.09, green: 0.64, blue: 0.29),
        Color(red: 0.08, green: 0.72, blue: 0.65),
        Color(red: 0.03, green: 0.57, blue: 0.70),
        Color(red: 0.39, green: 0.40, blue: 0.95),
        Color(red: 0.94, green: 0.27, blue: 0.27)
    ]

    /// Grouped "smaller items" slices, which stand for no single item.
    static let aggregateColor = Color(nsColor: .systemGray)

    static func visualizationColor(at index: Int) -> Color {
        visualizationColors[index % visualizationColors.count]
    }

    static func color(for category: FileCategory) -> Color {
        switch category {
        case .other:
            aggregateColor
        default:
            visualizationColor(at: FileCategory.allCases.firstIndex(of: category) ?? 0)
        }
    }

    /// Growth is what fills a disk, so it takes the warning colour.
    static func growthColor(_ byteCount: Int64) -> Color {
        byteCount > 0 ? .orange : .green
    }

    /// The colour of space in use: the icon's yellow, until the disk is nearly full.
    /// It is a colour of the data; controls keep the accent colour.
    static func capacityColor(usedFraction: Double) -> Color {
        switch usedFraction {
        case ..<0.85:
            .yellow
        case ..<0.95:
            .orange
        default:
            .red
        }
    }
}
