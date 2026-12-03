import CoreGraphics
import Foundation

struct WidgetProperty: Identifiable {
    let key: String
    let title: String
    let control: Control
    let initialValue: String

    var id: String { key }

    init(_ key: String, _ title: String, _ control: Control, _ initialValue: String = "") {
        self.key = key
        self.title = title
        self.control = control
        self.initialValue = initialValue
    }

    func value(in widget: Widget) -> String {
        let value = widget.properties?[key] ?? initialValue

        switch control {
        case .number(let range):
            let number = Int(value) ?? Int(initialValue) ?? range.lowerBound

            return String(min(max(number, range.lowerBound), range.upperBound))
        case .toggle:
            return value == "true" ? "true" : "false"
        case .choice(let options):
            return options.contains(value) ? value : initialValue
        case .text, .multiline:
            return value
        }
    }
}

extension WidgetKind {
    var properties: [WidgetProperty] {
        switch self {
        case .button:
            [WidgetProperty("text_alignment", "Text Alignment", .choice(["left", "center", "right"]), "center"),
             WidgetProperty("leading_icon", "Leading Icon", .choice(ButtonIcon.allCases.map(\.rawValue)), "none"),
             WidgetProperty("trailing_icon", "Trailing Icon", .choice(ButtonIcon.allCases.map(\.rawValue)), "none"),
             WidgetProperty("remove_border", "Remove Border", .toggle, "false"),
             WidgetProperty("remove_shadow", "Remove Shadow", .toggle, "false")]
        case .arc:
            [WidgetProperty("rotation", "Rotation", .number(0...359), "0"),
             WidgetProperty("mode", "Mode", .choice(["normal", "symmetrical", "reverse"]), "normal")]
        case .buttonMatrix:
            [WidgetProperty("map", "Button Labels (one per line)", .multiline, "One\nTwo\nThree"),
             WidgetProperty("one_checked", "One Checked Button", .toggle, "false")]
        case .calendar:
            [WidgetProperty("shown_year", "Year", .number(1900...2100), "2026"),
             WidgetProperty("shown_month", "Month", .number(1...12), "1")]
        case .chart:
            [WidgetProperty("type", "Chart Type", .choice(["line", "bar", "stacked", "scatter"]), "line"),
             WidgetProperty("values", "Series Values (comma separated)", .text, "20, 58, 36, 78, 56, 94")]
        case .dropdown, .roller:
            [WidgetProperty("options", "Options (one per line)", .multiline, "Option 1\nOption 2\nOption 3"),
             WidgetProperty("selected", "Selected Index", .number(0...255), "0")]
        case .gif, .image, .imageButton:
            [WidgetProperty("src", "Image Source", .text)]
        case .keyboard:
            [WidgetProperty("mode", "Layout", .choice(["text_lower", "text_upper", "text_arabic", "special", "number"]), "text_lower"),
             WidgetProperty("popovers", "Key Popovers", .toggle, "false"),
             WidgetProperty("textarea", "Text Area Widget ID", .text)]
        case .line:
            [WidgetProperty("points", "Points (x y)", .text, "(0 36) (52 6) (104 38)"),
             WidgetProperty("y_invert", "Invert Y Axis", .toggle, "false")]
        case .list:
            [WidgetProperty("row_spacing", "Row Spacing", .number(0...4096), "0")]
        case .scale:
            [WidgetProperty("total_tick_count", "Tick Count", .number(2...100), "11"),
             WidgetProperty("major_tick_every", "Major Tick Interval", .number(1...100), "5"),
             WidgetProperty("label_show", "Show Labels", .toggle, "true")]
        case .spanGroup:
            [WidgetProperty("text", "Span Text (one span per line)", .multiline, "Sample text"),
             WidgetProperty("overflow", "Overflow", .choice(["clip", "ellipsis"]), "clip")]
        case .spinbox:
            [WidgetProperty("digit_count", "Digits", .number(1...10), "5"),
             WidgetProperty("rollover", "Rollover", .toggle, "false")]
        case .spinner:
            [WidgetProperty("anim_duration", "Animation Duration (ms)", .number(1...60_000), "1000"),
             WidgetProperty("arc_sweep", "Sweep (degrees)", .number(180...360), "270")]
        case .table:
            [WidgetProperty("cells", "Cells (one row per line, separated by |)", .multiline, "Name | Value\nTemperature | 25°")]
        case .tabView:
            [WidgetProperty("tabs", "Tab Titles (one per line)", .multiline, "Overview\nDetails")]
        case .tileView:
            [WidgetProperty("rows", "Rows", .number(1...8), "1"),
             WidgetProperty("columns", "Columns", .number(1...8), "1")]
        case .toggle:
            [WidgetProperty("label", "Label", .text),
             WidgetProperty("label_position", "Label Position", .choice(["left", "right"]), "right")]
        default:
            []
        }
    }

    var needsImageSource: Bool { [.image, .gif, .imageButton].contains(self) }
}

extension Widget {
    var buttonLeadingIcon: ButtonIcon { ButtonIcon(rawValue: property("leading_icon")) ?? .none }
    var buttonTrailingIcon: ButtonIcon { ButtonIcon(rawValue: property("trailing_icon")) ?? .none }
    var buttonIconSlot: Int { min(20, contentWidth / 3) }

    var contentPadding: Int { min(max(0, padding ?? 0), max(0, (min(width, height) - 1) / 2)) }
    var contentWidth: Int { width - 2 * contentPadding }
    var contentHeight: Int { height - 2 * contentPadding }

    var listRowSpacing: Int { Int(property("row_spacing")) ?? 0 }

    var listRows: [(widget: Widget, y: Int)] {
        let spacing = listRowSpacing
        var y = 0

        return children.map { child in
            let row = (widget: child, y: y)

            if !child.hidden {
                y += child.height + spacing
            }

            return row
        }
    }

    static let switchLabelGap = 6

    var switchLabel: String {
        property("label").split(whereSeparator: \.isNewline).joined(separator: " ")
            .trimmingCharacters(in: .whitespaces)
    }

    var switchTrackWidth: Int { min(WidgetKind.toggle.size.width, max(1, (contentWidth - Self.switchLabelGap) / 2)) }
    var switchLabelWidth: Int { max(0, contentWidth - switchTrackWidth - Self.switchLabelGap) }
    var hasSwitchLabel: Bool { kind == .toggle && !switchLabel.isEmpty && switchLabelWidth > 0 }
    var switchLabelOnLeft: Bool { hasSwitchLabel && property("label_position") == "left" }

    var tileRows: Int { Int(property("rows")) ?? 1 }
    var tileColumns: Int { Int(property("columns")) ?? 1 }

    func tileIndex(for child: Widget) -> Int {
        let row = min(max(0, child.tileRow ?? 0), tileRows - 1)
        let column = min(max(0, child.tileColumn ?? 0), tileColumns - 1)

        return row * tileColumns + column
    }

    func siblings(of child: Widget) -> [Widget] {
        guard kind == .tileView else {
            return children
        }

        let index = tileIndex(for: child)

        return children.filter { tileIndex(for: $0) == index }
    }

    mutating func setProperty(_ value: String, for key: String) {
        let hadSwitchLabel = kind == .toggle && key == "label" && !switchLabel.isEmpty
        var values = properties ?? [:]

        values[key] = value
        properties = values

        if kind == .toggle, key == "label", !hadSwitchLabel, !switchLabel.isEmpty, width == kind.size.width {
            width = 120
        }
    }

    func property(_ key: String) -> String {
        kind.properties.first { $0.key == key }?.value(in: self) ?? ""
    }

    func lines(for key: String) -> [String] {
        property(key).split(whereSeparator: \.isNewline)
            .prefix(256)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    var chartValues: [Int] {
        property("values").split(separator: ",")
            .prefix(256)
            .compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
            .map { min(max($0, -32768), 32767) }
    }

    var tableRows: [[String]] {
        lines(for: "cells").prefix(32).map { row in
            row.split(separator: "|", omittingEmptySubsequences: false).prefix(16)
                .map { $0.trimmingCharacters(in: .whitespaces) }
        }
    }

    var linePoints: [CGPoint] {
        property("points").split(separator: ")").prefix(256).compactMap { point in
            let fields = point.split { $0 == "(" || $0.isWhitespace }

            guard fields.count == 2, let x = Int(fields[0]), let y = Int(fields[1]),
                  (-4096...4096).contains(x), (-4096...4096).contains(y) else {
                      return nil
                  }
            return CGPoint(x: x, y: y)
        }
    }

    var selectedOption: Int {
        min(Int(property("selected")) ?? 0, max(0, lines(for: "options").count - 1))
    }
}
