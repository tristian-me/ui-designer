import SwiftUI

struct CanvasGrid: View {
    let scale: CGFloat
    let ink: Color

    var body: some View {
        Canvas { context, size in
            var step = CGFloat(CanvasOptions.gridSpacing) * scale
            var lines = Path()

            while step < 3 {
                step *= 2
            }

            for x in stride(from: step, to: size.width, by: step) {
                lines.move(to: CGPoint(x: x, y: 0))
                lines.addLine(to: CGPoint(x: x, y: size.height))
            }

            for y in stride(from: step, to: size.height, by: step) {
                lines.move(to: CGPoint(x: 0, y: y))
                lines.addLine(to: CGPoint(x: size.width, y: y))
            }

            context.stroke(lines, with: .color(ink.opacity(0.18)), lineWidth: 0.5)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
