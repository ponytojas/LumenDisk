import SwiftUI

/// Diagonal stripes over a wash of the same colour, the convention for "not solid":
/// here, space that is occupied but would be given back on demand.
struct HatchFill: View {
    var spacing: Double = 5
    var lineWidth: Double = 1.5

    var body: some View {
        Canvas { context, size in
            var wash = context
            wash.opacity = 0.3
            wash.fill(Path(CGRect(origin: .zero, size: size)), with: .foreground)

            var path = Path()
            var x = -size.height
            while x < size.width {
                path.move(to: CGPoint(x: x, y: size.height))
                path.addLine(to: CGPoint(x: x + size.height, y: 0))
                x += spacing
            }
            context.stroke(path, with: .foreground, lineWidth: lineWidth)
        }
        .clipped()
        .accessibilityHidden(true)
    }
}
