import SwiftUI

struct WidgetInspector: View {
    @ObservedObject var workspace: Workspace
    @State private var styleSource: Widget?
    @State private var styleName = ""

    private var cleanStyleName: String {
        styleName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        if let widget = workspace.selectedWidget {
            Form {
                WidgetFields(widget: widget, source: .workspace(workspace),
                             expand: workspace.expandSelectedWidget(along:),
                             expandsToParent: workspace.selectedWidgetHasParent,
                             positionsAutomatically: workspace.isListRowSelected)

                if widget.kind == .button {
                    let screens = (workspace.project?.screens ?? []).filter { $0.id != workspace.activeScreenID }

                    Section("Navigation") {
                        Picker("Open Screen", selection: workspace.widgetBinding(widget, \.destinationScreenID)) {
                            Text("None").tag(nil as UUID?)
                            if let destination = widget.destinationScreenID,
                               !screens.contains(where: { $0.id == destination }) {
                                Text("Unavailable Screen").tag(Optional(destination))
                            }
                            ForEach(screens) { screen in
                                Text(screen.name).tag(Optional(screen.id))
                            }
                        }
                        .help("Open the selected screen when this button is clicked in LVGL")
                    }
                }

                if widget.kind.acceptsChildWidgetSheet {
                    ChildWidgetSection(parent: widget, workspace: workspace)
                }

                Section {
                    Button("Save Style…") {
                        styleName = ""
                        styleSource = widget
                    }
                }
            }
            .formStyle(.grouped)
            .id(widget.id)
            .sheet(item: $styleSource) { source in
                VStack(alignment: .leading, spacing: 16) {
                    Text("Save Style").font(.title2.bold())
                    TextField("Style Name", text: $styleName)
                    HStack {
                        Spacer()
                        Button("Cancel", role: .cancel) { styleSource = nil }
                            .keyboardShortcut(.cancelAction)
                        Button("Save") {
                            workspace.saveWidgetStyle(WidgetStyle(name: cleanStyleName, widget: source))
                            styleSource = nil
                        }
                        .keyboardShortcut(.defaultAction)
                        .disabled(cleanStyleName.isEmpty)
                    }
                }
                .padding(24)
                .frame(width: 360)
            }
        } else if let screen = workspace.screen {
            ScreenInspector(screen: screen, workspace: workspace)
                .id(screen.id)
        }
    }
}
