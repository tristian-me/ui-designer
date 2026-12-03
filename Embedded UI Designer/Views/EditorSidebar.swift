import SwiftUI

struct EditorSidebar: View {
    enum Mode {
        case widgets
        case screens
        case storyBoard
    }

    let project: DesignProject
    @ObservedObject var workspace: Workspace
    @Binding var mode: Mode
    let placeOnStoryBoard: (UUID) -> Void

    var body: some View {
        VStack(spacing: 0) {
            Picker("Sidebar View", selection: $mode) {
                Text("Story Board").tag(Mode.storyBoard)
                Text("Screens").tag(Mode.screens)
                Text("Widgets").tag(Mode.widgets)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(8)

            Divider()

            switch mode {
            case .widgets:
                if let screen = workspace.screen {
                    WidgetSidebar(screen: screen, workspace: workspace)
                } else {
                    Button("Show Screens") { mode = .screens }
                        .padding(8)
                    Spacer()
                }
            case .screens:
                List(selection: selectedScreen) {
                    ForEach(project.screens) { screen in
                        Label(screen.name, systemImage: "display")
                            .tag(screen.id)
                    }
                }
                .listStyle(.sidebar)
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
        .onChange(of: workspace.activeScreenID) { _, id in
            if id == nil && mode == .widgets {
                mode = .screens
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
