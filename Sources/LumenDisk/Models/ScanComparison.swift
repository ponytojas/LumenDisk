import Foundation

/// An earlier scan of the same folder, to show what grew and shrank since.
struct ScanComparison: Sendable {
    let baseline: FileNode
    let date: Date
}
