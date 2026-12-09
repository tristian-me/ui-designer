import SwiftUI

struct ScreenPreview: View {
    let screen: DesignScreen
    let display: DisplaySettings
    let style: ProjectStyle
    let scale: CGFloat
    var imagePreviews: [String: NSImage]?
    @ObservedObject var workspace: Workspace

    var body: some View {
        let size = CGSize(width: display.width, height: display.height)
        let shape = display.shape == .circular ? AnyShape(Circle()) : AnyShape(Rectangle())

        ZStack(alignment: .topLeading) {
            Color(rgb: display.depth.previewRGB(style.background(for: screen)))

            ForEach(screen.widgets) { widget in
                CanvasWidget(widget: widget, display: display, style: style, scale: scale,
                             options: CanvasOptions(), siblings: screen.widgets, parentSize: size,
                             parentOrigin: .zero, canvasSize: size, isEditable: false,
                             imagePreviews: imagePreviews, workspace: workspace)
            }
        }
        .frame(width: size.width * scale, height: size.height * scale)
        .clipShape(shape)
        .overlay { shape.stroke(.quaternary) }
    }
}
