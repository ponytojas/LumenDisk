import Foundation

enum SunburstMapAlgorithm {
    private static let maximumDepth = 2

    nonisolated static func segments(
        root: FileNode,
        rootChildren: [FileNode]? = nil
    ) -> [SunburstSegment] {
        var result: [SunburstSegment] = []
        appendChildren(
            rootChildren ?? root.children,
            parentID: root.id,
            parentStartDegrees: -90,
            parentEndDegrees: 270,
            depth: 0,
            ancestorIDs: [],
            rootBranchID: nil,
            rootColorIndex: nil,
            result: &result
        )
        return result
    }

    nonisolated private static func appendChildren(
        _ children: [FileNode],
        parentID: String,
        parentStartDegrees: Double,
        parentEndDegrees: Double,
        depth: Int,
        ancestorIDs: [String],
        rootBranchID: String?,
        rootColorIndex: Int?,
        result: inout [SunburstSegment]
    ) {
        guard depth <= maximumDepth, !children.isEmpty else { return }

        let parentSweep = parentEndDegrees - parentStartDegrees
        let visibleItems = consolidatedItems(
            children,
            parentID: parentID,
            parentSweep: parentSweep,
            depth: depth
        )
        let visibleBytes = visibleItems.reduce(into: Int64.zero) { $0 += $1.byteCount }
        guard visibleBytes > 0 else { return }

        var cursor = parentStartDegrees
        for (index, item) in visibleItems.enumerated() {
            let fraction = Double(item.byteCount) / Double(visibleBytes)
            let endDegrees = index == visibleItems.indices.last
                ? parentEndDegrees
                : cursor + parentSweep * fraction
            let segmentID = item.node?.id ?? "aggregate:\(parentID):\(depth)"
            let branchID = rootBranchID ?? segmentID
            let colorIndex = rootColorIndex ?? index
            let segment = SunburstSegment(
                id: segmentID,
                title: item.title,
                byteCount: item.byteCount,
                node: item.node,
                startDegrees: cursor,
                endDegrees: endDegrees,
                depth: depth,
                ancestorIDs: ancestorIDs,
                rootBranchID: branchID,
                colorIndex: colorIndex,
                siblingIndex: index
            )
            result.append(segment)

            if let node = item.node, node.canNavigate {
                appendChildren(
                    node.children,
                    parentID: node.id,
                    parentStartDegrees: cursor,
                    parentEndDegrees: endDegrees,
                    depth: depth + 1,
                    ancestorIDs: ancestorIDs + [segmentID],
                    rootBranchID: branchID,
                    rootColorIndex: colorIndex,
                    result: &result
                )
            }
            cursor = endDegrees
        }
    }

    nonisolated private static func consolidatedItems(
        _ children: [FileNode],
        parentID: String,
        parentSweep: Double,
        depth: Int
    ) -> [(title: String, byteCount: Int64, node: FileNode?)] {
        let maximumVisibleCount = depth == 0 ? 10 : 8
        let minimumVisibleCount = min(2, children.count)
        let totalBytes = children.reduce(into: Int64.zero) { $0 += $1.byteCount }
        guard totalBytes > 0 else { return [] }

        var visibleCount = 0
        for (index, child) in children.prefix(maximumVisibleCount).enumerated() {
            let sweep = parentSweep * Double(child.byteCount) / Double(totalBytes)
            if index < minimumVisibleCount || sweep >= 2.4 {
                visibleCount += 1
            } else {
                break
            }
        }

        var items = children.prefix(visibleCount).map {
            (title: $0.name, byteCount: $0.byteCount, node: Optional($0))
        }
        if children.count > visibleCount {
            let remainingBytes = children.dropFirst(visibleCount).reduce(into: Int64.zero) {
                $0 += $1.byteCount
            }
            items.append(
                (
                    title: String(localized: "\(children.count - visibleCount) smaller items"),
                    byteCount: remainingBytes,
                    node: nil
                )
            )
        }
        return items
    }
}
