import SwiftUI

@main
struct EmbeddedUIDesignerApp: App {
    @NSApplicationDelegateAdaptor(EditMenuDelegate.self) private var editMenuDelegate
    @StateObject private var workspace = Workspace()
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismissWindow) private var dismissWindow

    var body: some Scene {
        Window("Embedded UI Designer", id: "launcher") {
            LauncherPage(workspace: workspace)
                .frame(width: 540, height: 410)
        }
        .windowResizability(.contentSize)

        Window("Layout Editor", id: "editor") {
            EditorPage(workspace: workspace)
                .frame(minWidth: 880, minHeight: 560)
        }
        .defaultSize(width: 1160, height: 760)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
        .commands {
            CommandGroup(replacing: .undoRedo) {
                Button("Undo", action: workspace.undo)
                    .keyboardShortcut("z")
                    .disabled(!workspace.canUndo)
                Button("Redo", action: workspace.redo)
                    .keyboardShortcut("z", modifiers: [.command, .shift])
                    .disabled(!workspace.canRedo)
            }
            CommandGroup(after: .pasteboard) {
                Button("Duplicate Widget", action: workspace.duplicateSelectedWidget)
                    .keyboardShortcut("d")
                    .disabled(workspace.selectedWidget == nil)
                Button("Delete Widget", action: workspace.deleteSelectedWidget)
                    .keyboardShortcut(.delete, modifiers: .command)
                    .disabled(workspace.selectedWidget == nil)
            }
            CommandGroup(after: .newItem) {
                Button("Close Project") {
                    workspace.closeProject()
                    openWindow(id: "launcher")
                    dismissWindow(id: "editor")
                }
                .disabled(workspace.project == nil)
                Divider()
                Button("Project Style…") { workspace.showsProjectStyle = true }
                    .disabled(workspace.project == nil)
                Button("Style Manager…") { workspace.showsStyleManager = true }
                    .disabled(workspace.project == nil)
                Divider()
                Button("Save Project", action: workspace.save)
                    .keyboardShortcut("s")
                    .disabled(workspace.project == nil)
                Button("Save Project As YAML…", action: workspace.saveCopy)
                    .keyboardShortcut("s", modifiers: [.command, .shift])
                    .disabled(workspace.project == nil)
                Button("Export LVGL C…", action: workspace.export)
                    .keyboardShortcut("e", modifiers: [.command, .shift])
                    .disabled(workspace.project == nil)
            }
        }
        Window("Live LVGL Preview", id: "preview") {
            LivePreviewPage(workspace: workspace)
                .frame(minWidth: 300, minHeight: 220)
        }
        .defaultSize(width: 520, height: 420)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
    }
}
