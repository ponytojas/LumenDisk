import Foundation

/// A short fact about a cleanup candidate, shown as a chip on its row.
struct CleanupNote: Hashable, Sendable {
    enum Tone: Sendable {
        /// Evidence that nothing would be lost.
        case reassuring
        /// A reason to think twice.
        case caution
        case neutral
    }

    let text: String
    let tone: Tone
    /// The longer explanation, shown as a tooltip.
    var explanation: String?

    static func reassuring(_ text: String, _ explanation: String? = nil) -> CleanupNote {
        CleanupNote(text: text, tone: .reassuring, explanation: explanation)
    }

    static func caution(_ text: String, _ explanation: String? = nil) -> CleanupNote {
        CleanupNote(text: text, tone: .caution, explanation: explanation)
    }

    static func neutral(_ text: String, _ explanation: String? = nil) -> CleanupNote {
        CleanupNote(text: text, tone: .neutral, explanation: explanation)
    }
}
