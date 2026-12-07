import Foundation

struct ScanProgress: Sendable {
    var currentPath = ""
    var discoveredBytes: Int64 = 0
    var fileCount = 0
    var directoryCount = 0
    var inaccessibleCount = 0
    var collapsedDependencyCount = 0

    var totalItemCount: Int {
        fileCount + directoryCount
    }

    mutating func add(_ other: ScanProgress) {
        discoveredBytes += other.discoveredBytes
        fileCount += other.fileCount
        directoryCount += other.directoryCount
        inaccessibleCount += other.inaccessibleCount
        collapsedDependencyCount += other.collapsedDependencyCount
    }
}
