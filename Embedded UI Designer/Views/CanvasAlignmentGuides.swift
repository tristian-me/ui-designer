import SwiftUI

struct CanvasGuidePreference: PreferenceKey {
    static let defaultValue: [CanvasGuide] = []

    static func reduce(value: inout [CanvasGuide], nextValue: () -> [CanvasGuide]) {
        value.append(contentsOf: nextValue())
    }
}

struct CanvasAlignmentGuides: View {
    let guides: [CanvasGuide]
    let scale: CGFloat

    var body: some View {
        if !guides.isEmpty {
            Path { path in
                for guide in guides {
                    path.move(to: CGPoint(x: guide.start.x * scale, y: guide.start.y * scale))
                    path.addLine(to: CGPoint(x: guide.end.x * scale, y: guide.end.y * scale))
                }
            }
            .stroke(.pink, lineWidth: 1)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}
