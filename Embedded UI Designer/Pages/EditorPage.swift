import AppKit
import SwiftUI

struct EditorPage: View {
    private enum ScreenView {
        case canvas
        case livePreview
    }

    @ObservedObject var workspace: Workspace
    @Environment(\.openWindow) private var openWindow
    @State private var inspectorVisible = true
    @State private var canvasOptions = CanvasOptions()
    @State private var canvasZoom = 1.0
    @State private var screenView: ScreenView = .canvas
    @State private var sidebarMode: EditorSidebar.Mode = .screens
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
                    .navigationSplitViewColumnWidth(min: 170, ideal: 205, max: 230)
                } detail: {
                    if sidebarMode == .storyBoard {
                        StoryBoardCanvas(project: project, workspace: workspace,
                                         focus: $storyBoardFocus, zoom: $storyBoardZoom)
                    } else if let screen = workspace.screen {
                        HSplitView {
                            WidgetSidebar(screen: screen, workspace: workspace)
                                .frame(minWidth: 185, idealWidth: 215, maxWidth: 230)
                            screenDetail(project, screen: screen)
                                .frame(minWidth: 240, maxWidth: .infinity, maxHeight: .infinity)
                                .layoutPriority(1)
                        }
                        .navigationSubtitle(screen.name)
                    } else {
                        ContentUnavailableView("No Screen Selected", systemImage: "display",
                                               description: Text("Choose a screen from the sidebar."))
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

    private func screenDetail(_ project: DesignProject, screen: DesignScreen) -> some View {
        VStack(spacing: 0) {
            switch screenView {
            case .canvas:
                ScreenCanvas(display: project.display, screen: screen, style: project.style ?? ProjectStyle(),
                             options: canvasOptions, zoom: canvasZoom, workspace: workspace)
            case .livePreview:
                LivePreviewPage(workspace: workspace, zoom: canvasZoom)
            }
            Divider()
            CanvasFooter(display: project.display, zoom: $canvasZoom)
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
        if sidebarMode != .storyBoard, workspace.screen != nil {
            WidgetLayoutToolbar(workspace: workspace, showsLayerOrder: screenView == .canvas)
            if screenView == .canvas {
                CanvasToolbar(options: $canvasOptions)
            }
            ToolbarItem(placement: .primaryAction) {
                Picker("Screen View", selection: $screenView) {
                    Text("Canvas").tag(ScreenView.canvas)
                    Text("Live Preview").tag(ScreenView.livePreview)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                .help("Switch between the editor canvas and the live LVGL preview")
            }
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
