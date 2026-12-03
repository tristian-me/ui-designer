import SwiftUI

struct StyleManagerPage: View {
    @ObservedObject var workspace: Workspace
    @Environment(\.dismiss) private var dismiss
    @State private var selection: UUID?

    private var styles: [WidgetStyle] { workspace.project?.widgetStyles ?? [] }

    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                ForEach(WidgetKind.allCases) { kind in
                    let savedStyles = styles.filter { $0.kind == kind }

                    if savedStyles.isEmpty {
                        Label(kind.title, systemImage: kind.icon)
                    } else {
                        DisclosureGroup {
                            ForEach(savedStyles) { style in
                                Text(style.name).tag(style.id)
                            }
                        } label: {
                            Label(kind.title, systemImage: kind.icon)
                        }
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 175, ideal: 215)
        } detail: {
            if let style = styles.first(where: { $0.id == selection }) {
                WidgetStyleEditor(style: style, workspace: workspace)
                    .id(style)
            } else {
                ContentUnavailableView("Select a Style", systemImage: "paintbrush",
                                       description: Text("Save styles from the widget inspector."))
            }
        }
        .frame(minWidth: 600, minHeight: 440)
        .safeAreaInset(edge: .bottom) {
            HStack {
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding()
            .background(.bar)
        }
    }
}

private struct WidgetStyleEditor: View {
    let style: WidgetStyle
    @ObservedObject var workspace: Workspace
    @State private var name: String
    @State private var widget: Widget
    @State private var confirmsDeletion = false

    init(style: WidgetStyle, workspace: Workspace) {
        self.style = style
        self.workspace = workspace
        _name = State(initialValue: style.name)
        _widget = State(initialValue: style.draftWidget)
    }

    private var editedStyle: WidgetStyle {
        var edited = WidgetStyle(name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                                 widget: widget)
        edited.id = style.id

        return edited
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                TextField("Style Name", text: $name)
                WidgetFields(widget: widget, source: .draft($widget), appearanceOnly: true)
            }
            .formStyle(.grouped)

            Divider()
            HStack {
                Button("Delete Style…", role: .destructive) { confirmsDeletion = true }
                Spacer()
                Button("Apply Changes") { workspace.saveWidgetStyle(editedStyle) }
                    .disabled(editedStyle.name.isEmpty || editedStyle == style)
                    .keyboardShortcut(.defaultAction)
            }
            .padding()
        }
        .confirmationDialog("Delete \(style.name)?", isPresented: $confirmsDeletion) {
            Button("Delete Style", role: .destructive) { workspace.deleteWidgetStyle(style.id) }
        } message: {
            Text("Widgets already styled with this preset will keep their appearance.")
        }
    }
}
