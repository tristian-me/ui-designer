import AppKit
import Combine
import SwiftUI
import UniformTypeIdentifiers

final class Workspace: ObservableObject {
    private let files = ProjectFiles.library
    private let recentLocationsKey = "RecentExternalProjectLocations"
    private let removedLibraryProjectsKey = "RemovedRecentLibraryProjects"
    private let yamlTypes = [UTType(filenameExtension: "yaml"), UTType(filenameExtension: "yml")].compactMap { $0 }
    private var currentEntry: RecentProject?
    private var history = ProjectEditHistory()
    @Published private(set) var project: DesignProject?
    @Published private(set) var recentProjects: [RecentProjectRow] = []
    @Published private(set) var activeScreenID: UUID?
    @Published private(set) var openScreenIDs: [UUID] = []
    @Published var selectedWidgetID: UUID? {
        didSet {
            if selectedWidgetID != oldValue {
                history.endTextEdit()
            }
        }
    }
    @Published var errorMessage: String?
    @Published var exportLocation: URL?
    @Published var showsProjectStyle = false
    @Published var showsStyleManager = false
    private(set) var exportedPlaceholderCount = 0

    var canUndo: Bool { history.canUndo }
    var canRedo: Bool { history.canRedo }

    var screen: DesignScreen? {
        project?.screens.first { $0.id == activeScreenID }
    }

    var selectedWidget: Widget? {
        screen?.widgets.lazy.flatMap(\.descendants).first { $0.id == selectedWidgetID }
    }

    func loadRecentProjects() {
        perform {
            let external = externalProjects()
            let removed = removedLibraryProjects
            let library = try files.libraryEntries().filter { !removed.contains($0.url.standardizedFileURL.path) }
            let available = (library + external.compactMap(\.entry))
                .sorted { $0.project.modified > $1.project.modified }
            recentProjects = available.map(RecentProjectRow.init) + external.filter { $0.entry == nil }
        }
    }

    func create(_ project: DesignProject, in folder: URL, filename: String, firmware: ESPIDFProjectOptions) throws {
        guard let filename = ProjectFiles.yamlFilename(filename) else {
            throw CocoaError(.fileWriteInvalidFileName)
        }

        let accessing = folder.startAccessingSecurityScopedResource()

        defer {
            if accessing {
                folder.stopAccessingSecurityScopedResource()
            }
        }

        let location = try ProjectLocation(folder: folder, filename: filename)
        let url = try files.create(project, in: folder, filename: filename, firmware: firmware)
        activate(RecentProject(project: project, url: url, location: location))
    }

    func open(_ entry: RecentProject) throws {
        if let location = entry.location {
            let (current, refreshed) = try location.access { url in
                RecentProject(project: try files.read(url), url: url)
            }
            activate(RecentProject(project: current.project, url: current.url, location: refreshed),
                     replacing: entry.url)
        } else {
            activate(RecentProject(project: try files.read(entry.url), url: entry.url))
        }
    }

    func removeRecentProject(at url: URL) {
        perform {
            try saveExternalReferences(externalReferences.filter { $0.url != url })

            if url.deletingLastPathComponent().standardizedFileURL.path == files.directory.standardizedFileURL.path {
                var removed = removedLibraryProjects
                removed.insert(url.standardizedFileURL.path)
                UserDefaults.standard.set(removed.sorted(), forKey: removedLibraryProjectsKey)
            }

            loadRecentProjects()
        }
    }

    func showInFinder(_ entry: RecentProject) {
        perform {
            if let location = entry.location {
                _ = try location.access { url in
                    NSWorkspace.shared.activateFileViewerSelecting([url])
                }
            } else {
                NSWorkspace.shared.activateFileViewerSelecting([entry.url])
            }
        }
    }

    private func activate(_ entry: RecentProject, replacing previous: URL? = nil) {
        history = ProjectEditHistory()
        currentEntry = entry
        project = entry.project
        openScreenIDs = []
        remember(entry, replacing: previous)

        if entry.location == nil {
            var removed = removedLibraryProjects

            if removed.remove(entry.url.standardizedFileURL.path) != nil {
                UserDefaults.standard.set(removed.sorted(), forKey: removedLibraryProjectsKey)
            }
        }

        selectScreen(entry.project.screens.first?.id)
    }

    private var removedLibraryProjects: Set<String> {
        Set(UserDefaults.standard.stringArray(forKey: removedLibraryProjectsKey) ?? [])
    }

    private var externalReferences: [ProjectReference] {
        guard let data = UserDefaults.standard.data(forKey: recentLocationsKey) else {
            return []
        }

        return (try? PropertyListDecoder().decode([ProjectReference].self, from: data)) ?? []
    }

    private func externalProjects() -> [RecentProjectRow] {
        externalReferences.compactMap { reference in
            guard ["yaml", "yml"].contains(reference.url.pathExtension.lowercased()) else {
                return nil
            }

            guard let (entry, refreshed) = try? reference.location.access({ url in
                RecentProject(project: try files.read(url), url: url)
            }) else {
                return RecentProjectRow(unavailable: reference)
            }

            let project = RecentProject(project: entry.project, url: entry.url, location: refreshed)

            if refreshed != reference.location || entry.url != reference.url || reference.name != entry.project.name {
                remember(project, replacing: reference.url)
            }

            return RecentProjectRow(project)
        }
    }

    private func remember(_ entry: RecentProject, replacing previous: URL? = nil) {
        guard let location = entry.location else {
            return
        }

        let reference = ProjectReference(url: entry.url, location: location, name: entry.project.name)
        let references = externalReferences
        let others = references.filter { $0.url != entry.url && $0.url != previous }

        guard references.first != reference || references.count != others.count + 1 else {
            return
        }

        try? saveExternalReferences([reference] + Array(others.prefix(49)))
    }

    private func saveExternalReferences(_ references: [ProjectReference]) throws {
        let data = try PropertyListEncoder().encode(references)
        UserDefaults.standard.set(data, forKey: recentLocationsKey)
    }

    func openFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = yamlTypes
        panel.allowsMultipleSelection = false

        guard panel.runModal() == .OK, let url = panel.url else {
            return
        }

        perform {
            var imported = try files.read(url)
            let existing = try files.projects().first { $0.id == imported.id }

            if let existing, existing != imported {
                imported.id = UUID()
            }

            try files.save(imported)
            let url = files.directory.appending(path: "\(imported.id.uuidString).yaml")
            activate(RecentProject(project: imported, url: url))
        }
    }

    func closeProject() {

        history = ProjectEditHistory()
        project = nil
        currentEntry = nil
        openScreenIDs = []
        selectScreen(nil)
        loadRecentProjects()
    }

    func selectScreen(_ id: UUID?) {
        if let id {
            guard project?.screens.contains(where: { $0.id == id }) == true else {
                return
            }

            if !openScreenIDs.contains(id) {
                openScreenIDs.append(id)
            }
        }

        history.endTextEdit()
        activeScreenID = id
        selectedWidgetID = nil
    }

    func closeScreenTab(_ id: UUID) {
        guard let index = openScreenIDs.firstIndex(of: id) else {
            return
        }

        openScreenIDs.remove(at: index)

        if activeScreenID == id {
            let nextIndex = min(index, openScreenIDs.count - 1)
            selectScreen(nextIndex >= 0 ? openScreenIDs[nextIndex] : nil)
        }
    }

    func moveScreenTab(_ id: UUID, to targetID: UUID) {
        guard id != targetID,
              let source = openScreenIDs.firstIndex(of: id),
              let target = openScreenIDs.firstIndex(of: targetID) else {
            return
        }

        openScreenIDs.move(fromOffsets: IndexSet(integer: source),
                           toOffset: source < target ? target + 1 : target)
    }

    func placeOnStoryBoard(_ id: UUID) {
        change { project in
            var placements = project.storyBoard ?? []

            guard project.screens.contains(where: { $0.id == id }),
                  !placements.contains(where: { $0.id == id }) else {
                return
            }

            placements.append(StoryBoardPlacement.next(for: id, after: placements))
            project.storyBoard = placements
        }
    }

    func moveOnStoryBoard(_ id: UUID, to origin: CGPoint) {
        guard origin.x.isFinite, origin.y.isFinite else {
            return
        }

        change { project in
            guard let index = project.storyBoard?.firstIndex(where: { $0.id == id }) else {
                return
            }

            project.storyBoard?[index].x = max(StoryBoardPlacement.margin, origin.x)
            project.storyBoard?[index].y = max(StoryBoardPlacement.margin, origin.y)
        }
    }

    func removeFromStoryBoard(_ id: UUID) {
        change { project in
            project.removeStoryBoardPlacement(id)
        }
    }

    func addScreen(name: String, screenID: String) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let screenID = screenID.trimmingCharacters(in: .whitespacesAndNewlines)
        let screen = DesignScreen(name: name, screenID: screenID)

        guard let project, !name.isEmpty, DesignScreen.isValidID(screenID),
              !project.screens.contains(where: { $0.screenID == screenID }) else {
                  return
              }

        change { $0.screens.append(screen) }
        selectScreen(screen.id)
    }

    func updateScreen(_ id: UUID, name: String, screenID: String) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let screenID = screenID.trimmingCharacters(in: .whitespacesAndNewlines)

        guard activeScreenID == id, let project, !name.isEmpty, DesignScreen.isValidID(screenID),
              !project.screens.contains(where: { $0.id != id && $0.screenID == screenID }) else {
                  return
              }

        changeScreen { screen in
            screen.name = name
            screen.screenID = screenID
        }
    }

    func updateProjectSettings(name: String, style: ProjectStyle, clearingOverrides: Bool = false) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !name.isEmpty else {
            return
        }

        change { project in
            project.name = name
            project.style = style.isEmpty ? nil : style

            if clearingOverrides {
                project.clearProjectStyleOverrides()
            }
        }
    }

    func setScreenBackground(_ rgb: Int?, for id: UUID) {
        guard activeScreenID == id else {
            return
        }

        changeScreen { $0.backgroundColor = rgb.map { $0 & 0xffffff } }
    }

    func renameScreen(_ name: String) {
        changeScreen { $0.name = name }
    }

    func removeScreen() {
        guard let project, project.screens.count > 1, let id = activeScreenID else {
            return
        }

        change { project in
            project.screens.removeAll { $0.id == id }
            project.removeStoryBoardPlacement(id)
        }
        closeScreenTab(id)
    }

    func addWidget(_ kind: WidgetKind) {
        guard let display = project?.display else {
            return
        }

        let parent = selectedWidget.flatMap { $0.kind == .container ? $0 : nil }
        let widget = Widget(kind: kind, availableWidth: parent?.contentWidth ?? display.width,
                            availableHeight: parent?.contentHeight ?? display.height)
        if let parent {
            changeWidget(parent.id) { $0.children.append(widget) }
        } else {
            changeScreen { $0.widgets.append(widget) }
        }
        selectedWidgetID = widget.id
    }

    func deleteSelectedWidget() {
        guard let widget = selectedWidget else {
            return
        }

        if let editor = NSApp.keyWindow?.firstResponder as? NSTextView, editor.isEditable {
            editor.deleteToBeginningOfLine(nil)

            return
        }

        removeWidget(widget.id)
    }

    func addChildWidget(_ widget: Widget, to parentID: UUID) {
        guard let parent = screen?.widgets.lazy.flatMap(\.descendants).first(where: { $0.id == parentID }),
              parent.kind.acceptsChildWidgetSheet else {
            return
        }

        changeWidget(parentID) { $0.children.append(widget) }
        selectedWidgetID = widget.id
    }

    func duplicateSelectedWidget() {
        if let selectedWidgetID {
            duplicateWidget(selectedWidgetID)
        }
    }

    func duplicateWidget(_ id: UUID) {
        guard let screen, let path = widgetPath(to: id, in: screen.widgets), let widget = path.last else {
            return
        }

        let copy = widget.duplicate()
        let parent = path.dropLast().last
        let siblings = parent?.children ?? screen.widgets

        guard let index = siblings.firstIndex(where: { $0.id == id }) else {
            return
        }

        if let parent {
            changeWidget(parent.id) { $0.children.insert(copy, at: index + 1) }
        } else {
            changeScreen { $0.widgets.insert(copy, at: index + 1) }
        }

        selectedWidgetID = copy.id
    }

    func removeWidget(_ id: UUID) {
        changeScreen { removeWidget(id, from: &$0.widgets) }

        if selectedWidget == nil {
            selectedWidgetID = nil
        }
    }

    func canMoveSelectedWidget(_ direction: LayerMove) -> Bool {
        layerTarget(for: direction) != nil
    }

    func moveSelectedWidget(_ direction: LayerMove) {
        guard let target = layerTarget(for: direction) else {
            return
        }

        moveWidget(target.widgetID, relativeTo: target.siblingID, after: target.after,
                   on: target.screenID, in: target.containerID)
    }

    func centerSelectedWidget(along axes: Axis.Set = [.horizontal, .vertical]) {
        alignSelectedWidget(horizontal: axes.contains(.horizontal) ? .center : nil,
                            vertical: axes.contains(.vertical) ? .center : nil)
    }

    func expandSelectedWidget(along axes: Axis.Set) {
        guard let display = project?.display, let path = selectedWidgetPath, let widget = path.last else {
            return
        }

        let parent = path.dropLast().last

        updateWidget(widget.id) {
            if axes.contains(.horizontal) {
                $0.width = parent?.contentWidth ?? display.width
                $0.x = 0
            }

            if axes.contains(.vertical) {
                $0.height = parent?.contentHeight ?? display.height
                $0.y = 0
            }
        }
    }

    var selectedWidgetHasParent: Bool { (selectedWidgetPath?.count ?? 0) > 1 }

    func alignSelectedWidget(horizontal: ScreenAlignment? = nil, vertical: ScreenAlignment? = nil) {
        guard let display = project?.display, let path = selectedWidgetPath, let widget = path.last,
              !path.dropLast().contains(where: { $0.kind == .list }) else {
            return
        }

        let ancestors = path.dropLast()
        let parentX = ancestors.reduce(0) { $0 + $1.x + $1.contentPadding }
        let parentY = ancestors.reduce(0) { $0 + $1.y + $1.contentPadding }
        let x = horizontal.map { $0.offset(in: display.width - widget.width) - parentX }
        let y = vertical.map { $0.offset(in: display.height - widget.height) - parentY }

        updateWidget(widget.id) {
            if let x {
                $0.x = min(max(x, -4096), 4096)
            }

            if let y {
                $0.y = min(max(y, -4096), 4096)
            }
        }
    }

    var isListRowSelected: Bool { selectedWidgetPath?.dropLast().last?.kind == .list }
    var canAlignSelection: Bool {
        guard let path = selectedWidgetPath else {
            return false
        }

        return !path.dropLast().contains { $0.kind == .list }
    }

    private var selectedWidgetPath: [Widget]? {
        guard let selectedWidgetID, let screen else {
            return nil
        }

        return widgetPath(to: selectedWidgetID, in: screen.widgets)
    }

    private func widgetPath(to id: UUID, in widgets: [Widget]) -> [Widget]? {
        for widget in widgets {
            if widget.id == id {
                return [widget]
            }

            if let children = widgetPath(to: id, in: widget.children) {
                return [widget] + children
            }
        }

        return nil
    }

    private func layerTarget(for direction: LayerMove)
        -> (widgetID: UUID, siblingID: UUID, after: Bool, screenID: UUID, containerID: UUID?)? {
        guard let screen, let path = selectedWidgetPath, let widget = path.last else {
            return nil
        }

        let parent = path.dropLast().last
        let siblings = parent?.siblings(of: widget) ?? screen.widgets

        guard let index = siblings.firstIndex(where: { $0.id == widget.id }) else {
            return nil
        }

        let target = switch direction {
        case .forward: index + 1
        case .backward: index - 1
        case .back: siblings.startIndex
        case .front: siblings.endIndex - 1
        }
        guard siblings.indices.contains(target), target != index else {
            return nil
        }

        return (widget.id, siblings[target].id, target > index, screen.id, parent?.id)
    }

    @discardableResult
    func moveWidget(_ id: UUID, relativeTo targetID: UUID, after: Bool,
                    on screenID: UUID, in containerID: UUID?) -> Bool {
        var moved = false

        guard activeScreenID == screenID, id != targetID else {
            return false
        }

        if let containerID {
            changeWidget(containerID) {
                moved = reorderWidget(id, relativeTo: targetID, after: after, in: &$0.children)
            }
        } else {
            changeScreen {
                moved = reorderWidget(id, relativeTo: targetID, after: after, in: &$0.widgets)
            }
        }
        return moved
    }

    private func reorderWidget(_ id: UUID, relativeTo targetID: UUID, after: Bool,
                               in widgets: inout [Widget]) -> Bool {
        guard let source = widgets.firstIndex(where: { $0.id == id }),
              let target = widgets.firstIndex(where: { $0.id == targetID }) else {
                  return false
              }
        widgets.move(fromOffsets: IndexSet(integer: source), toOffset: target + (after ? 1 : 0))

        return true
    }

    func saveWidgetStyle(_ style: WidgetStyle) {
        guard !style.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return
        }

        change { project in
            var styles = project.widgetStyles ?? []

            if let index = styles.firstIndex(where: { $0.id == style.id }) {
                styles[index] = style
            } else {
                styles.append(style)
            }

            project.widgetStyles = styles
        }
    }

    func deleteWidgetStyle(_ id: UUID) {
        change { project in
            let styles = (project.widgetStyles ?? []).filter { $0.id != id }
            project.widgetStyles = styles.isEmpty ? nil : styles
        }
    }

    func applyWidgetStyle(_ style: WidgetStyle, to widgetID: UUID) {
        updateWidget(widgetID) { widget in
            style.apply(to: &widget)
        }
    }

    func updateWidget(_ id: UUID, _ update: (inout Widget) -> Void) {
        changeWidget(id, update)
    }

    func chooseImage(for widgetID: UUID) {
        let panel = NSOpenPanel()

        panel.allowedContentTypes = [.png, .jpeg, .heic, .tiff]
        panel.allowsMultipleSelection = false
        panel.prompt = "Add Image"

        guard let entry = currentEntry, panel.runModal() == .OK, let source = panel.url,
              currentEntry?.url == entry.url, selectedWidget?.id == widgetID else {
            return
        }

        perform {
            let filename: String

            if let location = entry.location {
                (filename, _) = try location.access { try ProjectImageAssets.importImage(at: source, beside: $0) }
            } else {
                filename = try ProjectImageAssets.importImage(at: source, beside: entry.url)
            }

            setWidgetProperty(filename, for: "src", on: widgetID, isText: false)
        }
    }

    func imagePreview(named filename: String) -> NSImage? {
        guard let entry = currentEntry else {
            return nil
        }

        if let location = entry.location {
            return try? location.access { ProjectImageAssets.preview(named: filename, beside: $0) }.0
        }

        return ProjectImageAssets.preview(named: filename, beside: entry.url)
    }

    func setWidgetProperty(_ value: String, for key: String, on widgetID: UUID, isText: Bool) {
        let field = isText ? ProjectEditHistory.TextField(screenID: activeScreenID, widgetID: widgetID,
                                                        property: .named(key)) : nil
        changeWidget(widgetID, textField: field) { widget in
            widget.setProperty(value, for: key)
        }
    }

    func widgetBinding<Value>(_ widget: Widget, _ keyPath: WritableKeyPath<Widget, Value>) -> Binding<Value> {
        Binding {
            self.selectedWidget.flatMap { $0.id == widget.id ? $0[keyPath: keyPath] : nil }
                ?? widget[keyPath: keyPath]
        } set: { value in
            let field = Value.self == String.self
                ? ProjectEditHistory.TextField(screenID: self.activeScreenID, widgetID: widget.id,
                                               property: .keyPath(keyPath)) : nil
            self.changeWidget(widget.id, textField: field) { $0[keyPath: keyPath] = value }
        }
    }

    func save() {
        guard let project, let entry = currentEntry else {
            return
        }

        perform {
            if let location = entry.location {
                let (url, refreshed) = try location.access { url in
                    try files.write(project, to: url)

                    return url
                }
                let saved = RecentProject(project: project, url: url, location: refreshed)
                currentEntry = saved
                remember(saved, replacing: entry.url)
            } else {
                try files.write(project, to: entry.url)
            }
        }
    }

    func saveCopy() {
        let panel = NSSavePanel()

        guard let project else {
            return
        }

        panel.allowedContentTypes = yamlTypes
        panel.nameFieldStringValue = files.projectFilename(for: project)

        guard panel.runModal() == .OK, let url = panel.url else {
            return
        }

        perform {
            try files.write(project, to: url)
        }
    }

    func export() {
        let panel = NSOpenPanel()

        guard let project else {
            return
        }

        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.prompt = "Export"
        panel.message = "Choose where to create the generated LVGL C files."

        guard panel.runModal() == .OK, let url = panel.url else {
            return
        }

        perform {
            let widgets = project.screens.flatMap(\.widgets).flatMap(\.descendants)
            let destination = try LVGLCExporter().export(project, into: url)
            exportedPlaceholderCount = widgets.count { $0.kind.requiresFirmware }
            exportLocation = destination
        }
    }

    func undo() {
        guard let current = snapshot, let previous = history.undo(from: current) else {
            return
        }

        restore(previous)
    }

    func redo() {
        guard let current = snapshot, let next = history.redo(from: current) else {
            return
        }

        restore(next)
    }

    private var snapshot: ProjectEditHistory.Snapshot? {
        project.map { ProjectEditHistory.Snapshot(project: $0, screenID: activeScreenID, widgetID: selectedWidgetID) }
    }

    private func restore(_ snapshot: ProjectEditHistory.Snapshot) {
        let screen = snapshot.project.screens.first { $0.id == snapshot.screenID }
        let selection = screen?.widgets.lazy.flatMap(\.descendants).first { $0.id == snapshot.widgetID }
        let screenIDs = Set(snapshot.project.screens.map(\.id))

        openScreenIDs.removeAll { !screenIDs.contains($0) }
        commit(snapshot.project)
        selectScreen(screen?.id)
        selectedWidgetID = selection?.id
    }

    private func change(textField: ProjectEditHistory.TextField? = nil, _ update: (inout DesignProject) -> Void) {
        guard let before = snapshot else {
            return
        }

        var edited = before.project
        update(&edited)

        guard edited != before.project else {
            return
        }

        history.record(before, textField: textField)
        commit(edited)
    }

    private func commit(_ updated: DesignProject) {
        var updated = updated
        updated.modified = Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded(.down))
        project = updated
        save()
    }

    private func changeScreen(textField: ProjectEditHistory.TextField? = nil, _ update: (inout DesignScreen) -> Void) {
        change(textField: textField) { project in
            guard let index = project.screens.firstIndex(where: { $0.id == activeScreenID }) else {
                return
            }

            update(&project.screens[index])
        }
    }

    private func changeWidget(_ id: UUID, textField: ProjectEditHistory.TextField? = nil, _ update: (inout Widget) -> Void) {
        changeScreen(textField: textField) { _ = changeWidget(id, in: &$0.widgets, update) }
    }

    private func changeWidget(_ id: UUID, in widgets: inout [Widget], _ update: (inout Widget) -> Void) -> Bool {
        for index in widgets.indices {
            if widgets[index].id == id {
                update(&widgets[index])

                return true
            }

            if changeWidget(id, in: &widgets[index].children, update) {
                return true
            }
        }

        return false
    }

    private func removeWidget(_ id: UUID, from widgets: inout [Widget]) {
        if let index = widgets.firstIndex(where: { $0.id == id }) {
            widgets.remove(at: index)

            return
        }

        for index in widgets.indices {
            removeWidget(id, from: &widgets[index].children)
        }
    }

    private func perform(_ task: () throws -> Void) {
        do {
            try task()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
