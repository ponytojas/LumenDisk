import Foundation

/// How much of a folder one kind of file takes.
struct FileTypeShare: Identifiable, Equatable, Sendable {
    let category: FileCategory
    let byteCount: Int64

    var id: FileCategory {
        category
    }
}
