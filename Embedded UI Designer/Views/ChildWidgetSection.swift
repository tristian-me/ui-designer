import SwiftUI

struct ChildWidgetSection: View {
    let parent: Widget
    @ObservedObject var workspace: Workspace
    @State private var showsAddWidget = false

    var body: some View {
        Section(parent.kind == .tileView ? "Tile Widgets" : "List Widgets") {
            Button {
                showsAddWidget = true
            } label: {
                Label("Add Widget…", systemImage: "plus")
            }

            ForEach(parent.children) { child in
                Button {
                    workspace.selectedWidgetID = child.id
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Label(child.title, systemImage: child.kind.icon)
                        if parent.kind == .tileView {
                            let index = parent.tileIndex(for: child)
                            let row = index / parent.tileColumns + 1
                            let column = index % parent.tileColumns + 1

                            Text("Row \(row), Column \(column)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .sheet(isPresented: $showsAddWidget) {
            AddChildWidgetPage(parent: parent) { widget in
                workspace.addChildWidget(widget, to: parent.id)
            }
        }
    }
}
