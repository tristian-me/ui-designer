import SwiftUI

struct ScreenInspector: View {
    let screen: DesignScreen
    @ObservedObject var workspace: Workspace
    @State private var name: String
    @State private var screenID: String

    init(screen: DesignScreen, workspace: Workspace) {
        self.screen = screen
        self.workspace = workspace
        _name = State(initialValue: screen.name)
        _screenID = State(initialValue: screen.screenID ?? "")
    }

    private var cleanName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var cleanID: String { screenID.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var duplicateID: Bool {
        workspace.project?.screens.contains { $0.id != screen.id && $0.screenID == cleanID } == true
    }

    private var canApply: Bool {
        !cleanName.isEmpty && DesignScreen.isValidID(cleanID) && !duplicateID
            && (cleanName != screen.name || cleanID != screen.screenID)
    }

    private var backgroundColor: Binding<Int> {
        Binding {
            let current = workspace.screen.flatMap { $0.id == screen.id ? $0 : nil } ?? screen

            return (workspace.project?.style ?? ProjectStyle()).background(for: current)
        } set: { color in
            workspace.setScreenBackground(color, for: screen.id)
        }
    }

    var body: some View {
        Form {
            Section {
                Label("Screen Settings", systemImage: "display").font(.headline)
                TextField("Name", text: $name)
                TextField("Screen ID", text: $screenID)
                    .help("Used in the exported C screen function")
                Text(duplicateID
                     ? "This screen ID is already in use."
                     : "Use up to 64 letters, digits, and underscores. Start with a letter or underscore.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section {
                Button("Apply Changes", action: apply)
                    .disabled(!canApply)
            }
            Section("Appearance") {
                ColorPicker("Background Color", selection: ColorBinding(backgroundColor).color, supportsOpacity: false)

                if screen.backgroundColor != nil {
                    Button("Use Project Background") { workspace.setScreenBackground(nil, for: screen.id) }
                }
            }
        }
        .formStyle(.grouped)
        .onSubmit(apply)
        .onChange(of: screen.name) { _, updated in name = updated }
        .onChange(of: screen.screenID) { _, updated in screenID = updated ?? "" }
    }

    private func apply() {
        guard canApply else {
            return
        }

        workspace.updateScreen(screen.id, name: cleanName, screenID: cleanID)
    }
}
