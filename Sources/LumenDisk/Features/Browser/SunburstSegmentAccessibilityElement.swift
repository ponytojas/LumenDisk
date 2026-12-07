import SwiftUI

/// Stands in for one drawn slice so assistive technologies can reach it.
struct SunburstSegmentAccessibilityElement: View {
    let segment: SunburstSegment
    let navigate: (FileNode) -> Void
    let openInFinder: (FileNode) -> Void
    let moveToBin: (FileNode) -> Void

    var body: some View {
        Button(segment.title, action: open)
            .accessibilityValue(value)
            .accessibilityHint(segment.node?.canNavigate == true ? "Opens this folder" : "")
            .accessibilityActions {
                if let node = segment.node {
                    Button("Show in Finder") { openInFinder(node) }
                    Button("Move to Bin") { moveToBin(node) }
                }
            }
    }

    private var value: String {
        let size = segment.byteCount.formatted(.byteCount(style: .file))
        let share = segment.fraction.formatted(.percent.precision(.fractionLength(1)))
        return String(localized: "\(size), \(share) of this folder")
    }

    private func open() {
        if let node = segment.node, node.canNavigate {
            navigate(node)
        }
    }
}
