import AppKit

/// Calls back when the space bar is pressed anywhere in the app's windows except while
/// typing. Quick Look works on what the pointer is over, which has no keyboard focus
/// for a regular shortcut to act on.
@MainActor
final class SpaceBarMonitor {
    private var monitor: Any?

    func start(_ action: @escaping @MainActor () -> Void) {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            guard event.keyCode == 49, modifiers.isEmpty,
                  // A text field's editor is an `NSText`: there, a space is a space.
                  !(event.window?.firstResponder is NSText)
            else { return event }
            MainActor.assumeIsolated(action)
            return nil
        }
    }

    func stop() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
        }
        monitor = nil
    }
}
