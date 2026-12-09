import SwiftUI

struct LauncherPage: View {
    @ObservedObject var workspace: Workspace
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismissWindow) private var dismissWindow
    @Environment(\.scenePhase) private var scenePhase
    @State private var selection: URL?
    @State private var creating = false
    @State private var unavailableProject: RecentProjectRow?

    private var selectedProject: RecentProjectRow? {
        workspace.recentProjects.first { $0.id == selection }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Label("Embedded UI Designer", systemImage: "display")
                .font(.largeTitle.bold())

            VStack(alignment: .leading, spacing: 8) {
                Text("Recent Projects").font(.headline)

                if workspace.recentProjects.isEmpty {
                    ContentUnavailableView("No Saved Projects", systemImage: "folder",
                                           description: Text("Create a project or open a saved YAML project."))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List(workspace.recentProjects, selection: $selection) { row in
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(row.name).font(.headline)

                                if let project = row.entry?.project {
                                    Text("\(project.display.dimensions) · \(project.display.shape.rawValue) · \(project.display.depth.rawValue)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }

                                if row.showsFolder {
                                    Text(row.url.deletingLastPathComponent().path(percentEncoded: false))
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                }
                            }
                            Spacer()

                            if row.entry == nil {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundStyle(.orange)
                                    .help("Project folder or file is unavailable")
                                    .accessibilityLabel("Project folder or file is unavailable")
                            }
                        }
                        .padding(.vertical, 4)
                        .tag(row.id)
                        .contextMenu {
                            Button("Open") { open(row) }

                            if let entry = row.entry {
                                Button("Show in Finder") { workspace.showInFinder(entry) }
                            }

                            Divider()
                            Button("Remove from Recent Projects") { remove(row) }
                        }
                    }
                    .listStyle(.inset)
                }
            }

            HStack {
                Button("Open YAML…") {
                    workspace.openFile()
                    showEditorIfOpen()
                }
                Button("Open Selected") {
                    if let selectedProject {
                        open(selectedProject)
                    }
                }
                .disabled(selectedProject == nil)
                Spacer()
                Button("New Project…") { creating = true }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .onAppear(perform: workspace.loadRecentProjects)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                workspace.loadRecentProjects()
            }
        }
        .sheet(isPresented: $creating) {
            NewProjectPage { project, folder, filename, firmware in
                try workspace.create(project, in: folder, filename: filename, firmware: firmware)
                creating = false
                showEditorIfOpen()
            }
        }
        .alert("Project Unavailable", isPresented: Binding {
            unavailableProject != nil
        } set: { presented in
            if !presented {
                unavailableProject = nil
            }
        }, presenting: unavailableProject) { row in
            Button("Remove from Recent Projects", role: .destructive) {
                remove(row)
            }
            Button("Cancel", role: .cancel) {}
        } message: { row in
            Text("The folder or project file for “\(row.name)” is no longer available. Remove it from Recent Projects?")
        }
        .workspaceError(workspace)
    }

    private func remove(_ row: RecentProjectRow) {
        workspace.removeRecentProject(at: row.url)

        if selection == row.id {
            selection = nil
        }
    }

    private func open(_ row: RecentProjectRow) {
        guard let entry = row.entry else {
            unavailableProject = row

            return
        }

        do {
            try workspace.open(entry)
            showEditorIfOpen()
        } catch {
            workspace.loadRecentProjects()

            if let refreshed = workspace.recentProjects.first(where: { $0.id == row.id }), refreshed.entry == nil {
                unavailableProject = refreshed
            } else {
                workspace.errorMessage = error.localizedDescription
            }
        }
    }

    private func showEditorIfOpen() {
        guard workspace.project != nil, workspace.errorMessage == nil else {
            return
        }

        openWindow(id: "editor")
        dismissWindow(id: "launcher")
    }
}
