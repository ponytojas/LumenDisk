import Foundation

/// The startup disk's free space on one day.
struct FreeSpaceSample: Codable, Equatable, Identifiable, Sendable {
    /// The start of the day the reading belongs to.
    let day: Date
    var availableByteCount: Int64

    var id: Date {
        day
    }
}
