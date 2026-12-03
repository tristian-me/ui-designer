import SwiftUI

struct CanvasFooter: View {
    let display: DisplaySettings
    @Binding var zoom: Double

    var body: some View {
        HStack(spacing: 10) {
            Text(display.dimensions)
                .monospacedDigit()
            Spacer(minLength: 0)
            Slider(value: $zoom, in: 0.25...3, step: 0.05) {
                Text("Canvas Zoom")
            }
            .labelsHidden()
            .frame(minWidth: 44, idealWidth: 96, maxWidth: 112)
            .accessibilityValue(zoom.formatted(.percent.precision(.fractionLength(0))))
            .help("Canvas zoom: \(zoom.formatted(.percent.precision(.fractionLength(0))))")

            HStack(spacing: 4) {
                ForEach(1...3, id: \.self) { factor in
                    Button("\(factor)×") { zoom = Double(factor) }
                        .buttonStyle(.bordered)
                        .tint(zoom == Double(factor) ? .accentColor : nil)
                        .accessibilityLabel("Zoom to \(factor) times")
                        .accessibilityAddTraits(zoom == Double(factor) ? .isSelected : [])
                }
            }
            Spacer(minLength: 0)
            Text(display.depth.title)
                .lineLimit(1)
        }
        .controlSize(.small)
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(.bar)
    }
}
