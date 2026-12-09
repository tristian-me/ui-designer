import SwiftUI

struct EditorSidebar: View {
    enum Mode {
        case screens
        case storyBoard
    }

    let project: DesignProject
    @ObservedObject var workspace: Workspace
    @Binding var mode: Mode
    let placeOnStoryBoard: (UUID) -> Void
    @State private var addingScreen = false
    @State private var screenToRename: DesignScreen?
    @State private var screenToDelete: DesignScreen?
    @State private var screenName = ""

    var body: some View {
        VStack(spacing: 0) {
            Picker("Sidebar View", selection: $mode) {
                Text("Story Board").tag(Mode.storyBoard)
                Text("Screens").tag(Mode.screens)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(8)

            Divider()

            switch mode {
            case .screens:
                List(selection: selectedScreen) {
                    ForEach(project.screens) { screen in
                        Label(screen.name, systemImage: "display")
                            .tag(screen.id)
                            .contextMenu {
                                Button("Rename…") {
                                    screenName = screen.name
                                    screenToRename = screen
                                }
                                Button("Delete Screen…", role: .destructive) {
                                    screenToDelete = screen
                                }
                                .disabled(project.screens.count == 1)
                            }
                    }
                }
                .listStyle(.sidebar)

                Divider()
                Button {
                    addingScreen = true
                } label: {
                    Label("Add Screen", systemImage: "plus")
                }
                .help("Add a screen to this project")
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(8)
            case .storyBoard:
                List {
                    ForEach(project.screens) { screen in
                        let placed = project.storyBoard?.contains(where: { $0.id == screen.id }) == true

                        Button {
                            placeOnStoryBoard(screen.id)
                        } label: {
                            HStack {
                                Label(screen.name, systemImage: "display")
                                Spacer()
                                Image(systemName: placed ? "checkmark" : "plus")
                                    .foregroundStyle(.secondary)
                                    .accessibilityHidden(true)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(placed ? "Show \(screen.name) on the Story Board" : "Add \(screen.name) to the Story Board")
                    }
                }
                .listStyle(.sidebar)
            }
        }
        .sheet(isPresented: $addingScreen) {
            NewScreenPage(usedIDs: Set(project.screens.compactMap(\.screenID)), add: workspace.addScreen)
        }
        .alert("Rename Screen", isPresented: showingRename, presenting: screenToRename) { screen in
            TextField("Screen Name", text: $screenName)
            Button("Rename") {
                workspace.renameScreen(screen.id, name: screenName)
            }
            .disabled(screenName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog("Delete this screen and its widgets?", isPresented: showingDelete,
                            presenting: screenToDelete) { screen in
            Button("Delete Screen", role: .destructive) {
                workspace.removeScreen(screen.id)
            }
        }
    }

    private var showingRename: Binding<Bool> {
        Binding {
            screenToRename != nil
        } set: { presented in
            if !presented {
                screenToRename = nil
            }
        }
    }

    private var showingDelete: Binding<Bool> {
        Binding {
            screenToDelete != nil
        } set: { presented in
            if !presented {
                screenToDelete = nil
            }
        }
    }

    private var selectedScreen: Binding<UUID?> {
        Binding {
            workspace.activeScreenID
        } set: { id in
            guard let id, id != workspace.activeScreenID else {
                return
            }

            workspace.selectScreen(id)
        }
    }
}
