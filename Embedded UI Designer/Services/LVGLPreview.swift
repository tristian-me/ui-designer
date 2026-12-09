import Foundation

enum LVGLPreview {
    static func request(screen: DesignScreen, project: DesignProject, workspace: Workspace) throws -> Data {
        let style = project.style ?? ProjectStyle()
        let display = project.display
        let sources = Set(screen.widgets.flatMap(\.descendants)
            .filter { $0.kind.needsImageSource }.map { $0.property("src") })
        var assets: [String: String] = [:]

        for source in sources where !source.isEmpty {
            assets[source] = workspace.imageData(named: source)?.base64EncodedString()
        }

        var request: [String: Any] = [
            "width": display.width,
            "height": display.height,
            "depth": display.depth.rawValue,
            "background": style.background(for: screen),
            "widgets": screen.widgets.map { widgetData($0, style: style) },
            "assets": assets
        ]
        request["primaryColor"] = style.primaryColor

        return try JSONSerialization.data(withJSONObject: request)
    }

    private static func widgetData(_ widget: Widget, style: ProjectStyle) -> [String: Any] {
        let lower = min(max(widget.range.lowerBound, -32768), 32767)
        let upper = min(max(widget.range.upperBound, -32768), 32767)
        let children = widget.kind == .list ? widget.listRows.map { row in
            var child = row.widget
            child.x = 0
            child.y = row.y

            return child
        } : widget.children
        var data: [String: Any] = [
            "kind": widget.kind.rawValue,
            "name": widget.name,
            "title": widget.title,
            "width": widget.width,
            "height": widget.height,
            "x": widget.x,
            "y": widget.y,
            "text": widget.text,
            "longMode": widget.longMode.rawValue,
            "iconSlot": widget.buttonIconSlot,
            "checked": widget.checked && widget.kind.canCheck,
            "disabled": widget.disabled,
            "hidden": widget.hidden,
            "minimum": lower,
            "maximum": upper,
            "value": min(max(widget.value, lower), upper),
            "brightness": min(max(widget.brightness, 0), 255),
            "color": widget.color,
            "oneLine": widget.oneLine,
            "placeholder": widget.placeholder,
            "contentWidth": widget.contentWidth,
            "contentHeight": widget.contentHeight,
            "properties": Dictionary(uniqueKeysWithValues: widget.kind.properties.map { ($0.key, $0.value(in: widget)) }),
            "children": children.map { child in
                var item = widgetData(child, style: style)
                if widget.kind == .tileView {
                    item["tile"] = widget.tileIndex(for: child)
                }

                return item
            }
        ]
        data["background"] = widget.background
        data["textColor"] = style.textColor(for: widget)
        data["font"] = style.font(for: widget)?.rawValue
        data["radius"] = widget.radius.map { min(max($0, 0), 4096) }
        if widget.padding != nil || widget.hasSwitchLabel {
            data["padding"] = widget.contentPadding
        }

        switch widget.kind {
        case .toggle where widget.hasSwitchLabel:
            data["switchLabel"] = widget.switchLabel
            data["switchTrackWidth"] = widget.switchTrackWidth
            data["switchLabelWidth"] = widget.switchLabelWidth
            data["switchTrackX"] = widget.switchLabelOnLeft ? widget.switchLabelWidth + Widget.switchLabelGap : 0
            data["switchLabelX"] = widget.switchLabelOnLeft ? 0 : widget.switchTrackWidth + Widget.switchLabelGap
        case .buttonMatrix:
            data["lines"] = widget.lines(for: "map")
        case .dropdown, .roller:
            data["lines"] = widget.lines(for: "options")
            data["selected"] = widget.selectedOption
        case .spanGroup:
            data["lines"] = widget.lines(for: "text")
        case .tabView:
            data["lines"] = widget.lines(for: "tabs")
        case .chart:
            data["chartValues"] = widget.chartValues
        case .line:
            data["points"] = widget.linePoints.map { [Int($0.x), Int($0.y)] }
        case .table:
            data["tableRows"] = widget.tableRows
            data["padding"] = widget.contentPadding
            data["cellBackground"] = widget.cellBackground
            data["cellTextColor"] = widget.cellTextColor
        case .list:
            data["rowSpacing"] = widget.listRowSpacing
        case .tileView:
            data["tileRows"] = widget.tileRows
            data["tileColumns"] = widget.tileColumns
        default:
            break
        }

        return data
    }
}

actor LVGLPreviewRenderer {
    static let shared = LVGLPreviewRenderer()

    func frame(for request: Data, width: Int, height: Int) throws -> Data {
        let manager = FileManager.default
        let helper = Bundle.main.bundleURL.appending(path: "Contents/Helpers/LVGLPreviewRenderer")
        let directory = manager.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let input = directory.appending(path: "layout.json")
        let output = directory.appending(path: "frame.raw")
        let diagnostics = directory.appending(path: "renderer.log")
        let process = Process()

        try Task.checkCancellation()
        guard manager.isExecutableFile(atPath: helper.path) else {
            throw LVGLPreviewError("The bundled LVGL renderer is missing.")
        }

        try manager.createDirectory(at: directory, withIntermediateDirectories: false)
        defer {
            try? manager.removeItem(at: directory)
        }

        try request.write(to: input)
        try Data().write(to: output)
        try Data().write(to: diagnostics)
        let inputHandle = try FileHandle(forReadingFrom: input)
        let outputHandle = try FileHandle(forWritingTo: output)
        let errorHandle = try FileHandle(forWritingTo: diagnostics)
        process.executableURL = helper
        process.standardInput = inputHandle
        process.standardOutput = outputHandle
        process.standardError = errorHandle
        try process.run()
        process.waitUntilExit()
        try Task.checkCancellation()

        guard process.terminationStatus == 0 else {
            let message = (try? String(contentsOf: diagnostics, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines)
            throw LVGLPreviewError(message.flatMap { $0.isEmpty ? nil : $0 } ?? "LVGL could not render this screen.")
        }

        let data = try Data(contentsOf: output)
        guard data.count == width * height * 4 else {
            throw LVGLPreviewError("LVGL returned an incomplete frame.")
        }

        return data
    }
}

nonisolated struct LVGLPreviewError: LocalizedError {
    var errorDescription: String?

    init(_ message: String) {
        errorDescription = message
    }
}
