import SwiftUI

/// A box like the overview's sections that answers to the pointer: a shade darker
/// under it, and another, giving a little, while pressed.
struct DashboardTileButtonStyle: ButtonStyle {
    let isHovered: Bool

    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: AppTheme.cornerRadius)
        let shade = !isEnabled ? 0 : configuration.isPressed ? 0.12 : isHovered ? 0.06 : 0

        configuration.label
            .opacity(isEnabled ? 1 : 0.4)
            .background(Color.primary.opacity(shade))
            .background(Color(nsColor: .controlBackgroundColor))
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(.separator)
            }
            .contentShape(shape)
            .scaleEffect(configuration.isPressed && isEnabled ? 0.98 : 1)
            .motion(AppMotion.highlight, value: shade)
    }
}
