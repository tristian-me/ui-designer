import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct StoryBoardCanvas: View {
    let project: DesignProject
    @ObservedObject var workspace: Workspace
    @Binding var focus: UUID?
    @Binding var zoom: Double
    @Environment(\.colorScheme) private var colorScheme

    private var placements: [StoryBoardPlacement] { project.storyBoard ?? [] }

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { viewport in
                ScrollViewReader { proxy in
                    ScrollView([.horizontal, .vertical]) {
                        StoryBoardContent(project: project, workspace: workspace, zoom: zoom,
                                          viewport: viewport.size)
                    }
                    .onChange(of: focus) { _, id in
                        if let id {
                            withAnimation {
                                proxy.scrollTo(id, anchor: .center)
                            }
                            focus = nil
                        }
                    }
                }
                .overlay {
                    if placements.isEmpty {
                        ContentUnavailableView("No Screens on the Story Board", systemImage: "point.3.connected.trianglepath.dotted",
                                               description: Text("Select a screen in the sidebar to add it."))
                            .allowsHitTesting(false)
                    }
                }
            }

            Divider()

            HStack {
                Button("Export PNG…", action: exportPNG)
                    .disabled(placements.isEmpty)

                Spacer()
                Slider(value: $zoom, in: 0.35...1.5, step: 0.05) {
                    Text("Story Board Zoom")
                }
                .labelsHidden()
                .frame(width: 130)
                Button(zoom.formatted(.percent.precision(.fractionLength(0)))) { zoom = 1 }
                    .help("Reset Story Board Zoom")
                    .monospacedDigit()
                    .frame(width: 62)
            }
            .padding(8)
        }
    }

    private func exportPNG() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = project.name + " Story Board.png"
        panel.prompt = "Export"

        guard panel.runModal() == .OK, let url = panel.url else {
            return
        }

        let screenIDs = Set(placements.map(\.id))
        let widgets = project.screens.filter { screenIDs.contains($0.id) }
            .flatMap(\.widgets).flatMap(\.descendants)
        let names = Set(widgets.filter { $0.kind == .image }.map { $0.property("src") })
        let previews = Dictionary(uniqueKeysWithValues: names.compactMap { name in
            workspace.imagePreview(named: name).map { (name, $0) }
        })
        let board = StoryBoardContent(project: project, workspace: workspace, zoom: 1,
                                      imagePreviews: previews)

        do {
            try StoryBoardPNG.write(board.environment(\.colorScheme, colorScheme), size: board.size, to: url)
        } catch {
            workspace.errorMessage = error.localizedDescription
        }
    }
}

struct StoryBoardContent: View {
    let project: DesignProject
    @ObservedObject var workspace: Workspace
    let zoom: CGFloat
    var viewport: CGSize?
    var imagePreviews: [String: NSImage]?

    private var placements: [StoryBoardPlacement] { project.storyBoard ?? [] }
    private var origin: CGPoint {
        guard viewport == nil else {
            return .zero
        }

        return CGPoint(x: placements.map(\.x).min() ?? 0, y: placements.map(\.y).min() ?? 0)
    }

    var size: CGSize {
        let cardSize = StoryBoardPlacement.cardSize
        let margin = StoryBoardPlacement.margin
        let width = ((placements.map(\.x).max() ?? 0) - origin.x + cardSize.width + 2 * margin) * zoom
        let height = ((placements.map(\.y).max() ?? 0) - origin.y + cardSize.height + 2 * margin) * zoom

        if let viewport {
            return CGSize(width: max(viewport.width, width, 1800 * zoom),
                          height: max(viewport.height, height, 1200 * zoom))
        }

        return CGSize(width: ceil(width), height: ceil(height))
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(placements) { placement in
                if let screen = project.screens.first(where: { $0.id == placement.id }) {
                    StoryBoardCard(placement: placement, screen: screen, display: project.display,
                                   style: project.style ?? ProjectStyle(), zoom: zoom, workspace: workspace,
                                   boardOrigin: origin, imagePreviews: imagePreviews)
                }
            }
        }
        .frame(width: size.width, height: size.height,
               alignment: .topLeading)
        .background(Color(nsColor: .underPageBackgroundColor))
        .overlayPreferenceValue(StoryBoardBounds.self) { anchors in
            GeometryReader { geometry in
                Canvas { context, _ in
                    for screen in project.screens {
                        guard let source = anchors[.screen(screen.id)] else {
                            continue
                        }

                        for button in screen.widgets.flatMap(\.descendants) {
                            guard let destination = button.destinationScreenID, destination != screen.id,
                                  let start = anchors[.button(button.id)], let target = anchors[.screen(destination)] else {
                                continue
                            }

                            let buttonBounds = geometry[start].intersection(geometry[source])

                            if !buttonBounds.isEmpty {
                                let path = arrow(from: buttonBounds, on: geometry[source], to: geometry[target])
                                context.stroke(path, with: .color(.accentColor),
                                               style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                            }
                        }
                    }
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    private func arrow(from button: CGRect, on source: CGRect, to screen: CGRect) -> Path {
        let dx = screen.midX - source.midX
        let dy = screen.midY - source.midY
        let horizontal = abs(dx) >= abs(dy)
        let direction: CGFloat = (horizontal ? dx : dy) >= 0 ? 1 : -1
        let lane = 12 * zoom * direction
        let head = 8 * zoom

        func point(_ along: CGFloat, _ across: CGFloat) -> CGPoint {
            return horizontal ? CGPoint(x: along, y: across) : CGPoint(x: across, y: along)
        }

        let startAlong = horizontal
            ? (direction > 0 ? button.maxX : button.minX)
            : (direction > 0 ? button.maxY : button.minY)
        let endAlong = horizontal
            ? (direction > 0 ? screen.minX : screen.maxX)
            : (direction > 0 ? screen.minY : screen.maxY)
        let startAcross = horizontal ? button.midY : button.midX
        let endAcross = (horizontal ? screen.midY : screen.midX)
            + max(-screen.width / 4, min(lane, screen.width / 4))
        let reach = max(24 * zoom, abs(endAlong - startAlong) / 2)

        return Path { path in
            path.move(to: point(startAlong, startAcross))
            path.addCurve(to: point(endAlong, endAcross),
                          control1: point(startAlong + direction * reach, startAcross),
                          control2: point(endAlong - direction * reach, endAcross))
            path.move(to: point(endAlong - direction * head, endAcross - head / 2))
            path.addLine(to: point(endAlong, endAcross))
            path.addLine(to: point(endAlong - direction * head, endAcross + head / 2))
        }
    }
}

private struct StoryBoardCard: View {
    let placement: StoryBoardPlacement
    let screen: DesignScreen
    let display: DisplaySettings
    let style: ProjectStyle
    let zoom: CGFloat
    @ObservedObject var workspace: Workspace
    let boardOrigin: CGPoint
    let imagePreviews: [String: NSImage]?
    @GestureState private var translation = CGSize.zero

    var body: some View {
        let size = StoryBoardPlacement.cardSize
        let location = origin(for: translation)

        VStack(spacing: 0) {
            HStack {
                Text(screen.name)
                    .font(.system(size: 14 * zoom, weight: .semibold))
                    .lineLimit(1)
                Spacer()
                if imagePreviews == nil {
                    Button {
                        workspace.removeFromStoryBoard(screen.id)
                    } label: {
                        Label("Remove \(screen.name) from Story Board", systemImage: "xmark")
                            .labelStyle(.iconOnly)
                            .padding(5)
                    }
                    .buttonStyle(.plain)
                    .help("Remove from Story Board")
                }
            }
            .padding(.horizontal, 10 * zoom)
            .frame(height: 36 * zoom)

            preview
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.bottom, 10 * zoom)
        .frame(width: size.width * zoom, height: size.height * zoom)
        .background(.background, in: RoundedRectangle(cornerRadius: 8 * zoom))
        .overlay {
            RoundedRectangle(cornerRadius: 8 * zoom).strokeBorder(.quaternary)
                .allowsHitTesting(false)
        }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(coordinateSpace: .global)
                .updating($translation) { drag, state, _ in state = drag.translation }
                .onEnded { drag in workspace.moveOnStoryBoard(screen.id, to: origin(for: drag.translation)) }
        )
        .id(screen.id)
        .padding(.leading, (location.x - boardOrigin.x + exportInset) * zoom)
        .padding(.top, (location.y - boardOrigin.y + exportInset) * zoom)
    }

    private var exportInset: CGFloat { imagePreviews == nil ? 0 : StoryBoardPlacement.margin }

    private var preview: some View {
        let displaySize = CGSize(width: display.width, height: display.height)
        let card = StoryBoardPlacement.cardSize
        let scale = min((card.width - 24) / displaySize.width, (card.height - 54) / displaySize.height) * zoom
        let shape = display.shape == .circular ? AnyShape(Circle()) : AnyShape(Rectangle())

        return ZStack(alignment: .topLeading) {
            Color(rgb: display.depth.previewRGB(style.background(for: screen)))

            ForEach(screen.widgets) { widget in
                CanvasWidget(widget: widget, display: display, style: style, scale: scale,
                             options: CanvasOptions(), siblings: screen.widgets, parentSize: displaySize,
                             parentOrigin: .zero, canvasSize: displaySize, isEditable: false,
                             imagePreviews: imagePreviews, workspace: workspace)
            }
        }
        .frame(width: displaySize.width * scale, height: displaySize.height * scale)
        .clipShape(shape)
        .overlay { shape.stroke(.quaternary) }
        .transformAnchorPreference(key: StoryBoardBounds.self, value: .bounds) { anchors, anchor in
            anchors[.screen(screen.id)] = anchor
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func origin(for offset: CGSize) -> CGPoint {
        let margin = StoryBoardPlacement.margin

        return CGPoint(x: max(margin, placement.x + offset.width / zoom),
                       y: max(margin, placement.y + offset.height / zoom))
    }
}

struct StoryBoardBounds: PreferenceKey {
    enum Element: Hashable {
        case screen(UUID)
        case button(UUID)
    }

    static let defaultValue: [Element: Anchor<CGRect>] = [:]

    static func reduce(value: inout [Element: Anchor<CGRect>], nextValue: () -> [Element: Anchor<CGRect>]) {
        value.merge(nextValue(), uniquingKeysWith: { _, latest in latest })
    }
}
