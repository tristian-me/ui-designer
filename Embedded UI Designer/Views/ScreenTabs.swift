import SwiftUI

struct ScreenTabs: View {
    let project: DesignProject
    @ObservedObject var workspace: Workspace
    @State private var adding = false
    @State private var renaming = false
    @State private var removing = false
    @State private var newName = ""

    var body: some View {
        HStack(spacing: 8) {
            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    HStack(spacing: 6) {
                        ForEach(openScreens) { screen in
                            tab(for: screen)
                                .id(screen.id)
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .onChange(of: workspace.activeScreenID) { _, id in
                    if let id {
                        proxy.scrollTo(id)
                    }
                }
            }
            Button { adding = true } label: { Label("Add Screen", systemImage: "plus") }
                .labelStyle(.iconOnly)
                .help("Add Screen")
        }
        .padding(8)
        .sheet(isPresented: $adding) {
            NewScreenPage(usedIDs: Set(project.screens.compactMap(\.screenID)), add: workspace.addScreen)
        }
        .alert("Rename Screen", isPresented: $renaming) {
            TextField("Screen Name", text: $newName)
            Button("Rename") {
                let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)

                if !name.isEmpty {
                    workspace.renameScreen(name)
                }
            }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog("Delete this screen and its widgets?", isPresented: $removing) {
            Button("Delete Screen", role: .destructive, action: workspace.removeScreen)
        }
    }

    private var openScreens: [DesignScreen] {
        workspace.openScreenIDs.compactMap { id in
            project.screens.first { $0.id == id }
        }
    }

    private func tab(for screen: DesignScreen) -> some View {
        let selected = workspace.activeScreenID == screen.id
        let tabIDs = workspace.openScreenIDs

        return HStack(spacing: 2) {
            Button {
                if !selected {
                    workspace.selectScreen(screen.id)
                }
            } label: {
                Text(screen.name)
                    .font(.callout.weight(.medium))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: 160)
                    .padding(.vertical, 4)
                    .padding(.leading, 8)
                    .contentShape(Rectangle())
                    .draggable(screen.id.uuidString)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(selected ? .isSelected : [])
            .help(screen.name)

            Button {
                workspace.closeScreenTab(screen.id)
            } label: {
                Label("Close \(screen.name)", systemImage: "xmark")
                    .labelStyle(.iconOnly)
                    .font(.caption2.weight(.semibold))
                    .padding(6)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Close Tab")
        }
        .background(selected ? Color.accentColor.opacity(0.2) : Color.secondary.opacity(0.1),
                    in: RoundedRectangle(cornerRadius: 5))
        .dropDestination(for: String.self) { items, _ in
            guard items.count == 1, let item = items.first, let id = UUID(uuidString: item) else {
                return
            }

            withAnimation {
                workspace.moveScreenTab(id, to: screen.id)
            }
        }
        .contextMenu {
            if let index = tabIDs.firstIndex(of: screen.id) {
                if index > 0 {
                    Button("Move Left") {
                        workspace.moveScreenTab(screen.id, to: tabIDs[index - 1])
                    }
                }

                if index + 1 < tabIDs.count {
                    Button("Move Right") {
                        workspace.moveScreenTab(screen.id, to: tabIDs[index + 1])
                    }
                }
            }

            Button("Close Tab") { workspace.closeScreenTab(screen.id) }
            Divider()
            Button("Rename…") {
                workspace.selectScreen(screen.id)
                newName = screen.name
                renaming = true
            }
            Button("Delete Screen…", role: .destructive) {
                workspace.selectScreen(screen.id)
                removing = true
            }
            .disabled(project.screens.count == 1)
        }
    }
}
