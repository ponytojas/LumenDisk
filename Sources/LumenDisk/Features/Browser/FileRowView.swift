import SwiftUI

struct FileRowView: View {
    let node: FileNode
    /// Share of the folder being shown, from 0 to 1.
    let fraction: Double
    /// Colour of this item's slice in the disk map, when it has one of its own.
    let color: Color?
    let isHighlighted: Bool
    /// The keyboard is on this row.
    var isSelected = false
    /// Change since the earlier scan, when one is being compared.
    var growth: Int64?
    var isNew = false
    let navigate: (FileNode) -> Void
    let quickLook: (FileNode) -> Void
    let openInFinder: (FileNode) -> Void
    let moveToBin: (FileNode) -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: openNode) {
            HStack(spacing: AppTheme.contentSpacing) {
                Image(systemName: node.systemImage)
                    .font(.title3)
                    .frame(width: 24)
                    .foregroundStyle(color ?? .secondary)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(node.name)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer(minLength: AppTheme.itemSpacing)
                        if let growth, growth != 0 {
                            Text(isNew ? String(localized: "New") : Self.signed(growth))
                                .font(.caption.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(AppTheme.growthColor(growth))
                                .help("Compared with the earlier scan: \(Self.signed(growth))")
                        }
                        Text(node.byteCount, format: .byteCount(style: .file))
                            .monospacedDigit()
                            .contentTransition(.numericText())
                            .motion(AppMotion.figure, value: node.byteCount)
                    }

                    CapacityBar(fraction: fraction, tint: color ?? .secondary, height: 4)

                    HStack(spacing: AppTheme.compactSpacing) {
                        Text(detail)
                            .lineLimit(1)
                        Spacer(minLength: AppTheme.itemSpacing)
                        Text(fraction, format: .percent.precision(.fractionLength(1)))
                            .monospacedDigit()
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .opacity(node.canNavigate ? 1 : 0)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, AppTheme.sectionSpacing)
            .padding(.vertical, AppTheme.itemSpacing)
            .background(
                isSelected
                    ? AnyShapeStyle(.tint.opacity(0.18))
                    : isHighlighted || isHovered ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.clear)
            )
            .motion(AppMotion.highlight, value: isSelected)
            .motion(AppMotion.highlight, value: isHighlighted || isHovered)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityLabel(accessibilityLabel)
        .accessibilityHint(node.canNavigate ? "Opens this folder" : "")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityAction(named: "Quick Look") {
            quickLook(node)
        }
        .accessibilityAction(named: "Move to Bin") {
            moveToBin(node)
        }
        .contextMenu {
            FileContextMenu(
                node: node,
                navigate: navigate,
                quickLook: quickLook,
                openInFinder: openInFinder,
                moveToBin: moveToBin
            )
        }
    }

    private var detail: String {
        var parts: [String] = []
        if let dependencyKind = node.dependencyKind {
            parts.append(dependencyKind.title)
        } else if node.isDirectory {
            parts.append(String(localized: "\(node.indexedFileCount.formatted()) files"))
        }
        if let date = node.lastModifiedDate {
            parts.append(date.formatted(.relative(presentation: .named)))
        }
        return parts.joined(separator: " · ")
    }

    /// A size with its sign, such as "+1.2 GB".
    static func signed(_ byteCount: Int64) -> String {
        let size = abs(byteCount).formatted(.byteCount(style: .file))
        return byteCount < 0 ? "−\(size)" : "+\(size)"
    }

    private func openNode() {
        if node.canNavigate {
            navigate(node)
        }
    }

    private var accessibilityLabel: String {
        let size = node.byteCount.formatted(.byteCount(style: .file))
        if let dependencyKind = node.dependencyKind {
            return String(localized: "\(node.name), \(dependencyKind.title), contents collapsed, \(size)")
        }
        return "\(node.name), \(size)"
    }
}
