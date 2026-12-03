import SwiftUI

struct CanvasWidget: View {
    let widget: Widget
    let display: DisplaySettings
    let style: ProjectStyle
    let scale: CGFloat
    let options: CanvasOptions
    let siblings: [Widget]
    let parentSize: CGSize
    let parentOrigin: CGPoint
    let canvasSize: CGSize
    var positionedByList = false
    var isEditable = true
    var imagePreviews: [String: NSImage]?
    @ObservedObject var workspace: Workspace
    @GestureState private var dragPosition: CGPoint?
    @State private var imagePreview: NSImage?

    private var width: CGFloat { CGFloat(widget.width) * scale }
    private var height: CGFloat { CGFloat(widget.height) * scale }
    private var selection: UUID? { isEditable ? workspace.selectedWidgetID : nil }
    private var selected: Bool { selection == widget.id }

    private var visibleChildren: [Widget] {
        if widget.kind == .list {
            return listChildren
        }

        guard widget.kind == .tileView else {
            return widget.children
        }

        let selectedChild = widget.children.first { child in
            child.descendants.contains { $0.id == selection }
        }
        let tile = selectedChild.map(widget.tileIndex(for:)) ?? 0

        return widget.children.filter { widget.tileIndex(for: $0) == tile }
    }

    private var listChildren: [Widget] {
        let rows = widget.listRows
        let selectedRow = rows.first { row in
            row.widget.descendants.contains { $0.id == selection }
        }
        let scrollOffset = selectedRow.map { max(0, min($0.y, $0.y + $0.widget.height - widget.contentHeight)) } ?? 0

        return rows.map { row in
            var child = row.widget
            child.x = 0
            child.y = row.y - scrollOffset

            return child
        }
    }

    private var guides: [CanvasGuide] {
        guard options.showsAlignmentGuides, let dragPosition else {
            return []
        }

        return options.guides(for: widget, at: dragPosition, siblings: siblings,
                              parentOrigin: parentOrigin, canvasSize: canvasSize)
    }

    var body: some View {
        let children = visibleChildren
        let inset = CGFloat(widget.contentPadding)

        if !widget.hidden || selected {
            ZStack(alignment: .topLeading) {
                artwork

                ForEach(children) { child in
                    CanvasWidget(widget: child, display: display, style: style, scale: scale, options: options,
                                 siblings: children,
                                 parentSize: CGSize(width: widget.contentWidth, height: widget.contentHeight),
                                 parentOrigin: CGPoint(x: parentOrigin.x + CGFloat(widget.x) + inset,
                                                       y: parentOrigin.y + CGFloat(widget.y) + inset),
                                 canvasSize: canvasSize, positionedByList: widget.kind == .list,
                                 isEditable: isEditable, imagePreviews: imagePreviews, workspace: workspace)
                        .offset(x: inset * scale, y: inset * scale)
                }
            }
            .frame(width: width, height: height, alignment: .topLeading)
            .clipped()
            .contentShape(Rectangle())
            .opacity(widget.hidden ? 0.35 : widget.disabled ? 0.65 : 1)
            .overlay {
                if selected {
                    Rectangle().strokeBorder(Color.accentColor, lineWidth: 2)
                        .allowsHitTesting(false)
                }
            }
            .transformAnchorPreference(key: StoryBoardBounds.self, value: .bounds) { anchors, anchor in
                if !isEditable, widget.kind == .button, widget.destinationScreenID != nil {
                    anchors[.button(widget.id)] = anchor
                }
            }
            .offset(x: (dragPosition?.x ?? CGFloat(widget.x)) * scale,
                    y: (dragPosition?.y ?? CGFloat(widget.y)) * scale)
        }
    }

    private var artwork: some View {
        let image = imagePreviews?[widget.property("src")] ?? imagePreview
        let artwork = WidgetArtwork(widget: widget, display: display, style: style, scale: scale, imagePreview: image)
            .frame(width: width, height: height)
            .task(id: widget.kind == .image ? widget.property("src") : "") {
                if imagePreviews == nil {
                    imagePreview = widget.kind == .image ? workspace.imagePreview(named: widget.property("src")) : nil
                }
            }

        return Group {
            if isEditable {
                artwork
                    .contentShape(Rectangle())
                    .onTapGesture { workspace.selectedWidgetID = widget.id }
                    .gesture(
                        DragGesture(coordinateSpace: .global)
                            .updating($dragPosition) { drag, state, _ in
                                state = position(for: drag.translation)
                            }
                            .onEnded { drag in move(by: drag.translation) },
                        including: positionedByList ? .none : .all
                    )
                    .accessibilityLabel(widget.title)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { workspace.selectedWidgetID = widget.id }
                    .preference(key: CanvasGuidePreference.self, value: guides)
            } else {
                artwork
            }
        }
    }

    private func position(for translation: CGSize) -> CGPoint {
        options.position(for: widget, movedBy: translation, scale: scale, siblings: siblings,
                         parentSize: parentSize, parentOrigin: parentOrigin, canvasSize: canvasSize)
    }

    private func move(by translation: CGSize) {
        let destination = position(for: translation)
        workspace.selectedWidgetID = widget.id
        workspace.updateWidget(widget.id) {
            $0.x = Int(destination.x)
            $0.y = Int(destination.y)
        }
    }
}
