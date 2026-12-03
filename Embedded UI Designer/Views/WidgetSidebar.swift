import SwiftUI

struct WidgetSidebar: View {
    let screen: DesignScreen
    @ObservedObject var workspace: Workspace
    @State private var widgetSearch = ""
    @State private var rowFrames: [UUID: CGRect] = [:]
    @State private var dropTarget: WidgetLayerDrop?

    private var filteredKinds: [WidgetKind] {
        let query = widgetSearch.trimmingCharacters(in: .whitespacesAndNewlines)

        return WidgetKind.allCases
            .filter { query.isEmpty || $0.title.localizedCaseInsensitiveContains(query) || $0.rawValue.localizedCaseInsensitiveContains(query) }
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    var body: some View {
        VSplitView {
            ScrollView {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Widget Tree")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.vertical, 4)

                    Button {
                        workspace.selectedWidgetID = nil
                    } label: {
                        Label(screen.name, systemImage: "display")
                    }
                    .buttonStyle(.plain)
                    .padding(.vertical, 4)

                    ForEach(screen.widgets) { widget in
                        WidgetTreeRow(widget: widget, screenID: screen.id, siblingIDs: screen.widgets.map(\.id),
                                      rowFrames: rowFrames, dropTarget: $dropTarget, workspace: workspace)
                            .padding(.leading, 12)
                    }
                    if screen.widgets.isEmpty {
                        Text("Choose a widget below.").foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .coordinateSpace(name: WidgetTreeCoordinateSpace.rows)
                .onPreferenceChange(WidgetTreeFrames.self) { rowFrames = $0 }
                .id(screen.id)
            }
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 130)

            List {
                Section("Widget Library") {
                    TextField("Find a widget", text: $widgetSearch)
                        .textFieldStyle(.roundedBorder)
                    if filteredKinds.isEmpty {
                        Text("No matching widgets").foregroundStyle(.secondary)
                    }

                    ForEach(filteredKinds) { kind in
                        Button {
                            workspace.addWidget(kind)
                        } label: {
                            Label(kind.title, systemImage: kind.icon)
                                .padding(.trailing, kind.requiresFirmware ? 18 : 0)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .overlay(alignment: .trailing) {
                                    if kind.requiresFirmware {
                                        Image(systemName: "info.circle")
                                            .foregroundStyle(.secondary)
                                            .accessibilityHidden(true)
                                    }
                                }
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(kind.requiresFirmware ? "Add \(kind.title) as a layout placeholder" : "Add \(kind.title)")
                    }
                }
            }
            .listStyle(.sidebar)
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 160)
        }
        .frame(minWidth: 0, maxWidth: .infinity)
    }
}

private struct WidgetTreeRow: View {
    let widget: Widget
    let screenID: UUID
    var containerID: UUID? = nil
    let siblingIDs: [UUID]
    let rowFrames: [UUID: CGRect]
    @Binding var dropTarget: WidgetLayerDrop?
    @ObservedObject var workspace: Workspace
    @State private var expanded = true
    @GestureState private var isDragging = false

    var body: some View {
        if widget.kind.canContainWidgets {
            DisclosureGroup(isExpanded: $expanded) {
                ForEach(widget.children) { child in
                    WidgetTreeRow(widget: child, screenID: screenID, containerID: widget.id,
                                  siblingIDs: widget.siblings(of: child).map(\.id), rowFrames: rowFrames,
                                  dropTarget: $dropTarget, workspace: workspace)
                }
            } label: {
                row
            }
            .contextMenu { widgetActions }
        } else {
            row.contextMenu { widgetActions }
        }
    }

    private var selected: Bool { workspace.selectedWidgetID == widget.id }

    private var row: some View {
        HStack(spacing: 6) {
            Label(widget.title, systemImage: widget.kind.icon)
                .lineLimit(1)
                .opacity(widget.hidden ? 0.5 : 1)

            Spacer(minLength: 6)

            if widget.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .help("Missing widget ID")
                    .accessibilityLabel("Missing widget ID")
            }
        }
        .padding(.horizontal, 6)
        .frame(minHeight: 26)
        .foregroundStyle(selected ? Color.white : Color.primary)
        .background {
            if selected {
                RoundedRectangle(cornerRadius: 5).fill(Color.accentColor)
            }
        }
        .background {
            GeometryReader { geometry in
                Color.clear.preference(key: WidgetTreeFrames.self, value: [
                    widget.id: geometry.frame(in: .named(WidgetTreeCoordinateSpace.rows))
                ])
            }
        }
        .overlay(alignment: dropTarget?.after == true ? .bottom : .top) {
            if dropTarget?.id == widget.id {
                Rectangle().fill(Color.accentColor).frame(height: 2)
                    .allowsHitTesting(false)
            }
        }
        .contentShape(Rectangle())
        .opacity(isDragging ? 0.55 : 1)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { workspace.selectedWidgetID = widget.id }
        .onTapGesture { workspace.selectedWidgetID = widget.id }
        .highPriorityGesture(reorderGesture)
        .onChange(of: isDragging) { _, active in
            if !active {
                dropTarget = nil
            }
        }
    }

    private var reorderGesture: some Gesture {
        DragGesture(minimumDistance: 6, coordinateSpace: .named(WidgetTreeCoordinateSpace.rows))
            .updating($isDragging) { _, active, _ in active = true }
            .onChanged { drag in dropTarget = destination(at: drag.location) }
            .onEnded { drag in
                let target = destination(at: drag.location)
                dropTarget = nil

                if let target {
                    workspace.moveWidget(widget.id, relativeTo: target.id, after: target.after,
                                         on: screenID, in: containerID)
                }
            }
    }

    private func destination(at point: CGPoint) -> WidgetLayerDrop? {
        let siblings = siblingIDs.compactMap { id in rowFrames[id].map { (id, $0) } }

        guard let (id, frame) = siblings.min(by: { abs($0.1.midY - point.y) < abs($1.1.midY - point.y) }),
              id != widget.id, frame.insetBy(dx: -16, dy: -12).contains(point) else {
                  return nil
              }
        return WidgetLayerDrop(id: id, after: point.y >= frame.midY)
    }

    @ViewBuilder
    private var widgetActions: some View {
        Button("Duplicate Widget") { workspace.duplicateWidget(widget.id) }
        Button("Delete Widget", role: .destructive) { workspace.removeWidget(widget.id) }
    }
}

private enum WidgetTreeCoordinateSpace {
    case rows
}

private struct WidgetLayerDrop {
    let id: UUID
    let after: Bool
}

private struct WidgetTreeFrames: PreferenceKey {
    static let defaultValue: [UUID: CGRect] = [:]

    static func reduce(value: inout [UUID: CGRect], nextValue: () -> [UUID: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, latest in latest })
    }
}
