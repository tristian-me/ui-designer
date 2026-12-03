import SwiftUI

struct ProjectStylePage: View {
    @ObservedObject var workspace: Workspace
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var style: ProjectStyle

    init(workspace: Workspace) {
        self.workspace = workspace
        _name = State(initialValue: workspace.project?.name ?? "")
        _style = State(initialValue: workspace.project?.style ?? ProjectStyle())
    }

    private var cleanName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Project Style").font(.title2.bold())
            Form {
                TextField("Project Name", text: $name)
                ProjectFontPicker(title: "Default Font", inheritedTitle: "LVGL Default", font: $style.font)
                ColorOverride("Default Text Color", value: $style.textColor, defaultColor: 0x161616)
                ColorOverride("Default Screen Background", value: $style.screenBackground, defaultColor: 0xffffff)
                ColorOverride("Primary Color", value: $style.primaryColor, defaultColor: 0x1473d2)
            }
            .formStyle(.grouped)
            .fixedSize(horizontal: false, vertical: true)

            HStack {
                Button("Apply to All Screens & Widgets") {
                    apply(clearingOverrides: true)
                }
                .disabled(cleanName.isEmpty)
                .help("Clear custom screen backgrounds, widget fonts, text colors, and button backgrounds")
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Apply") {
                    apply()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(cleanName.isEmpty)
            }
        }
        .padding(24)
        .frame(width: 430)
    }

    private func apply(clearingOverrides: Bool = false) {
        guard !cleanName.isEmpty else {
            return
        }

        workspace.updateProjectSettings(name: cleanName, style: style, clearingOverrides: clearingOverrides)
        dismiss()
    }
}
