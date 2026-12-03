import AppKit
import SwiftUI

struct EditorPage: View {
    @ObservedObject var workspace: Workspace
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismissWindow) private var dismissWindow
    @State private var inspectorVisible = true
    @State private var canvasOptions = CanvasOptions()
    @State private var canvasZoom = 1.0
    @State private var sidebarMode: EditorSidebar.Mode = .widgets
    @State private var storyBoardFocus: UUID?
    @State private var storyBoardZoom = 1.0

    var body: some View {

        Group {
            if let project = workspace.project {
                NavigationSplitView {
                    EditorSidebar(project: project, workspace: workspace, mode: $sidebarMode) { id in
                        workspace.placeOnStoryBoard(id)
                        storyBoardFocus = id
                    }
                    .navigationSplitViewColumnWidth(min: 190, ideal: 220, max: 300)
                } detail: {
                    if sidebarMode == .storyBoard {
                        StoryBoardCanvas(project: project, workspace: workspace,
                                         focus: $storyBoardFocus, zoom: $storyBoardZoom)
                    } else {
                        editorCanvas(project)
                    }
                }
                .navigationTitle(project.name)
                .toolbar { toolbar }
            } else {
                ContentUnavailableView("No Project Open", systemImage: "folder")
            }
        }
        .onDisappear {
            if workspace.project != nil {
                openWindow(id: "launcher")
                workspace.closeProject()
            }
        }
        .sheet(isPresented: $workspace.showsProjectStyle) {
            ProjectStylePage(workspace: workspace)
        }
        .sheet(isPresented: $workspace.showsStyleManager) {
            StyleManagerPage(workspace: workspace)
        }
        .alert("Export Complete", isPresented: Binding {
            workspace.exportLocation != nil
        } set: { presented in
            if !presented {
                workspace.exportLocation = nil
            }
        }) {
            Button("Show in Finder") {
                if let url = workspace.exportLocation {
                    NSWorkspace.shared.activateFileViewerSelecting([url])
                }
            }
            Button("Done", role: .cancel) {}
        } message: {
            Text(exportMessage)
        }
        .workspaceError(workspace)
    }

    private func editorCanvas(_ project: DesignProject) -> some View {
        VStack(spacing: 0) {
            ScreenTabs(project: project, workspace: workspace)
            Divider()
            if let screen = workspace.screen {
                ScreenCanvas(display: project.display, screen: screen, style: project.style ?? ProjectStyle(),
                             options: canvasOptions, zoom: canvasZoom, workspace: workspace)
                Divider()
                CanvasFooter(display: project.display, zoom: $canvasZoom)
            } else {
                ContentUnavailableView("No Screen Open", systemImage: "display",
                                       description: Text("Choose a screen from the sidebar."))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .inspector(isPresented: $inspectorVisible) {
            WidgetInspector(workspace: workspace)
                .inspectorColumnWidth(min: 230, ideal: 260, max: 340)
        }
    }

    private var exportMessage: String {
        let path = workspace.exportLocation?.path ?? ""
        let count = workspace.exportedPlaceholderCount

        guard count > 0 else {
            return path
        }

        return "\(path)\n\nFirmware widget placeholders: \(count)."
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            Button {
                workspace.closeProject()
                openWindow(id: "launcher")
                dismissWindow(id: "editor")
            } label: {
                Label("Projects", systemImage: "folder")
            }
        }
        if sidebarMode != .storyBoard {
            WidgetLayoutToolbar(workspace: workspace)
            CanvasToolbar(options: $canvasOptions)
        }
        ToolbarItemGroup(placement: .primaryAction) {
            Button(action: workspace.save) { Label("Save", systemImage: "square.and.arrow.down") }
            Button(action: workspace.export) { Label("Export LVGL C", systemImage: "square.and.arrow.up") }
            if sidebarMode != .storyBoard {
                Button {
                    inspectorVisible.toggle()
                } label: {
                    Label("Inspector", systemImage: "sidebar.right")
                }
            }
        }
    }
}
