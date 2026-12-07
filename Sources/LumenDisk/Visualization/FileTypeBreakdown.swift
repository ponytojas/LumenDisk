import Foundation

/// Splits a folder's size by kind of file.
enum FileTypeBreakdown {
    /// Largest first, without the kinds the folder has none of. The shares add up to
    /// the folder's size.
    static func shares(of node: FileNode) -> [FileTypeShare] {
        var totals: [FileCategory: Int64] = [:]
        add(node, to: &totals)
        // Folders take a little space of their own; it belongs to no kind of file.
        let counted = totals.values.reduce(0, +)
        totals[.other, default: 0] += max(0, node.byteCount - counted)

        return totals
            .filter { $0.value > 0 }
            .map { FileTypeShare(category: $0.key, byteCount: $0.value) }
            .sorted { ($0.byteCount, $1.category.rawValue) > ($1.byteCount, $0.category.rawValue) }
    }

    private static func add(_ node: FileNode, to totals: inout [FileCategory: Int64]) {
        guard node.isDirectory else {
            totals[FileCategory.category(forFileNamed: node.name), default: 0] += node.byteCount
            return
        }
        if node.dependencyKind != nil {
            totals[.dependencies, default: 0] += node.byteCount
        } else if node.name.hasSuffix(".app") {
            // An app is one thing to its user, whatever files it is made of.
            totals[.apps, default: 0] += node.byteCount
        } else {
            for child in node.children {
                add(child, to: &totals)
            }
        }
    }
}
