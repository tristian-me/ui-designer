import Foundation

struct WidgetStyle: Codable, Hashable, Identifiable {
    var id = UUID()
    var name: String
    var kind: WidgetKind
    var background: Int?
    var textColor: Int?
    var cellBackground: Int?
    var cellTextColor: Int?
    var font: ProjectStyle.Font?
    var radius: Int?
    var padding: Int?
    var ledColor: Int?
    var ledBrightness: Int?

    init(name: String, widget: Widget) {
        self.name = name
        kind = widget.kind
        background = widget.background
        textColor = widget.textColor
        cellBackground = widget.cellBackground
        cellTextColor = widget.cellTextColor
        font = widget.font
        radius = widget.radius
        padding = widget.padding

        if kind == .led {
            ledColor = widget.color
            ledBrightness = widget.brightness
        }
    }

    var draftWidget: Widget {
        var widget = Widget(kind: kind, availableWidth: 100, availableHeight: 100)
        apply(to: &widget)

        return widget
    }

    func apply(to widget: inout Widget) {
        guard widget.kind == kind else {
            return
        }

        widget.background = background
        widget.textColor = textColor
        widget.cellBackground = cellBackground
        widget.cellTextColor = cellTextColor
        widget.font = font
        widget.radius = radius
        widget.padding = padding

        if let ledColor {
            widget.color = ledColor
        }

        if let ledBrightness {
            widget.brightness = ledBrightness
        }
    }
}
