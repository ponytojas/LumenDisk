import SwiftUI

/// The app's few animations, so the same kind of change moves the same way on every
/// screen. Apply them with `motion(_:value:)`, which leaves them out for people who
/// asked for less motion.
enum AppMotion {
    /// A number rolling to a new value.
    static let figure = Animation.snappy(duration: 0.3)
    /// A highlight arriving under the pointer or the keyboard.
    static let highlight = Animation.easeOut(duration: 0.12)
    /// Something opening, closing, arriving or leaving within a screen.
    static let layout = Animation.snappy(duration: 0.28)
    /// One screen giving way to another.
    static let screen = Animation.smooth(duration: 0.3)
    /// A bar drawing itself when it first appears, or moving to a new value.
    static let draw = Animation.easeOut(duration: 0.7)
}
