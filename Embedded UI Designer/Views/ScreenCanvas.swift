import SwiftUI

struct ScreenCanvas: View {
    let display: DisplaySettings
    let screen: DesignScreen
    let style: ProjectStyle
    let options: CanvasOptions
    let zoom: Double
    @ObservedObject var workspace: Workspace

    var body: some View {
        GeometryReader { geometry in
            ScrollView([.horizontal, .vertical]) {
                panel
                    .padding(28)
                    .frame(minWidth: geometry.size.width, minHeight: geometry.size.height)
                    .background {
                        Color(nsColor: .underPageBackgroundColor)
                            .onTapGesture { workspace.selectedWidgetID = nil }
                    }
            }
            .defaultScrollAnchor(.center, for: .initialOffset)
            .defaultScrollAnchor(.center, for: .sizeChanges)
        }
    }

    private var panel: some View {
        let canvasSize = CGSize(width: display.width, height: display.height)
        let scale = CGFloat(zoom)
        let background = display.depth.previewRGB(style.background(for: screen))
        let gridInk = ColorDepth.luminance(background) < 128 ? Color.white : Color.black

        return ZStack(alignment: .topLeading) {
            Color(rgb: background).onTapGesture { workspace.selectedWidgetID = nil }

            if options.showsGrid {
                CanvasGrid(scale: scale, ink: gridInk)
            }

            ForEach(screen.widgets) { widget in
                CanvasWidget(widget: widget, display: display, style: style, scale: scale, options: options,
                             siblings: screen.widgets, parentSize: canvasSize, parentOrigin: .zero,
                             canvasSize: canvasSize, workspace: workspace)
            }
        }
        .frame(width: canvasSize.width * scale, height: canvasSize.height * scale)
        .overlayPreferenceValue(CanvasGuidePreference.self) { guides in
            CanvasAlignmentGuides(guides: guides, scale: scale)
        }
        .clipShape(panelShape)
        .contentShape(panelShape)
        .overlay {
            panelShape.stroke(.quaternary)
                .allowsHitTesting(false)
        }
        .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
        .id(screen.id)
        .accessibilityLabel("Screen canvas, \(display.dimensions)")
    }

    private var panelShape: AnyShape {
        if display.shape == .circular {
            AnyShape(Circle())
        }
        else {
            AnyShape(Rectangle())
        }
    }
}
