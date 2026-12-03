struct ProjectStyle: Codable, Equatable {
    var font: Font?
    var textColor: Int?
    var screenBackground: Int?
    var primaryColor: Int?

    var isEmpty: Bool {
        font == nil && textColor == nil && screenBackground == nil && primaryColor == nil
    }

    func background(for screen: DesignScreen) -> Int {
        (screen.backgroundColor ?? screenBackground ?? 0xffffff) & 0xffffff
    }

    func font(for widget: Widget) -> Font? {
        widget.font ?? font
    }

    func textColor(for widget: Widget) -> Int? {
        widget.textColor ?? textColor
    }
}

extension DesignProject {
    mutating func clearProjectStyleOverrides() {
        for index in screens.indices {
            screens[index].backgroundColor = nil
            screens[index].widgets.clearProjectStyleOverrides()
        }
    }
}

private extension Array where Element == Widget {
    mutating func clearProjectStyleOverrides() {
        for index in indices {
            self[index].textColor = nil
            self[index].font = nil

            if self[index].kind == .button {
                self[index].background = nil
            }

            self[index].children.clearProjectStyleOverrides()
        }
    }
}
