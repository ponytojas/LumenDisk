import Foundation

struct DependencySizeResult: Sendable {
    let byteCount: Int64
    let inaccessibleCount: Int
    /// Newest file modification time inside the folder, in seconds since 1970.
    let lastModified: Int64
}
