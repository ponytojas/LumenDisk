import Foundation

/// Picks the biggest files out of a whole scan, wherever they are.
struct LargeFileFinder: Sendable {
    /// How long a file must have gone unchanged to be listed.
    enum Age: String, CaseIterable, Identifiable, Sendable {
        case any
        case sixMonths
        case oneYear
        case twoYears

        var id: String {
            rawValue
        }

        var title: String {
            switch self {
            case .any:
                String(localized: "Any age")
            case .sixMonths:
                String(localized: "Unchanged for 6 months")
            case .oneYear:
                String(localized: "Unchanged for a year")
            case .twoYears:
                String(localized: "Unchanged for 2 years")
            }
        }

        var interval: TimeInterval? {
            let day: TimeInterval = 86_400
            switch self {
            case .any:
                return nil
            case .sixMonths:
                return 182 * day
            case .oneYear:
                return 365 * day
            case .twoYears:
                return 730 * day
            }
        }
    }

    var age = Age.any
    /// Only files of this kind, or every kind when `nil`.
    var category: FileCategory?
    var limit = 200
    var now = Date()

    func largestFiles(in root: FileNode) -> [LargeFile] {
        let newestAllowed = age.interval.map { Int64(now.timeIntervalSince1970 - $0) }
        var found: [LargeFile] = []
        // Nothing smaller than this can still make the list.
        var threshold: Int64 = 0

        func visit(_ node: FileNode) {
            for child in node.children {
                // Children are sorted by size, and a folder is at least as big as
                // anything inside it, so the rest of this folder cannot qualify either.
                if child.byteCount <= threshold { break }
                if child.isDirectory {
                    if child.dependencyKind == nil { visit(child) }
                    continue
                }
                if let newestAllowed, child.lastModified == 0 || child.lastModified > newestAllowed {
                    continue
                }
                let fileCategory = FileCategory.category(forFileNamed: child.name)
                if let category, fileCategory != category { continue }

                found.append(
                    LargeFile(
                        parentPath: child.parentPath,
                        name: child.name,
                        byteCount: child.byteCount,
                        lastModified: child.lastModified,
                        category: fileCategory
                    )
                )
                if found.count >= limit * 4 {
                    trim(&found)
                    threshold = found.last?.byteCount ?? 0
                }
            }
        }

        visit(root)
        trim(&found)
        return found
    }

    private func trim(_ files: inout [LargeFile]) {
        files.sort { ($0.byteCount, $1.path) > ($1.byteCount, $0.path) }
        if files.count > limit {
            files.removeLast(files.count - limit)
        }
    }
}
