import SwiftUI

/// A checkbox that can also show the "some, not all" dash a group needs.
struct MixedCheckboxStyle: ToggleStyle {
    let isMixed: Bool

    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            Image(systemName: symbolName(isOn: configuration.isOn))
                .font(.title3)
                .foregroundStyle(configuration.isOn || isMixed ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
                .contentTransition(.symbolEffect(.replace))
                .motion(AppMotion.highlight, value: symbolName(isOn: configuration.isOn))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityValue(isMixed ? "Mixed" : configuration.isOn ? "Selected" : "Not selected")
    }

    private func symbolName(isOn: Bool) -> String {
        if isOn { return "checkmark.square.fill" }
        return isMixed ? "minus.square.fill" : "square"
    }
}
