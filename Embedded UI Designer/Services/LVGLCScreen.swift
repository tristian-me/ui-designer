import Foundation

struct LVGLCScreen {
    let screen: DesignScreen
    let function: String
    let resolver: String
    let style: ProjectStyle
    let navigationCallbacks: [UUID: String]

    var source: String {
        let widgets = screen.widgets.flatMap(\.descendants)
        let ids = Dictionary(uniqueKeysWithValues: widgets.enumerated().map { ($0.element.id, "widget_\($0.offset + 1)") })
        let body = screen.widgets.flatMap { widgetCode($0, parent: "screen", ids: ids) }
        let links = widgets.filter { $0.kind == .keyboard }.flatMap { keyboard in
            let name = keyboard.property("textarea")

            guard !name.isEmpty,
                  let target = widgets.first(where: { $0.kind == .textArea && $0.name == name }),
                  let keyboardID = ids[keyboard.id], let targetID = ids[target.id] else {
                      return [String]()
                  }
            return guarded("LV_USE_KEYBOARD && LV_USE_TEXTAREA", ["lv_keyboard_set_textarea(\(keyboardID), \(targetID));"])
        }

        let lines = (body + links).map { $0.hasPrefix("#") ? $0 : "    " + $0 }.joined(separator: "\n")

        return """
            lv_obj_t *\(function)(void)
            {
                lv_obj_t *screen = lv_obj_create(NULL);
                if (screen == NULL) return NULL;
                lv_obj_set_style_pad_all(screen, 0, 0);
                lv_obj_set_style_bg_color(screen, \(colorCode(style.background(for: screen))), 0);
                lv_obj_set_style_bg_opa(screen, LV_OPA_COVER, 0);
                lv_obj_remove_flag(screen, LV_OBJ_FLAG_SCROLLABLE);
            \(lines)
                return screen;
            }
            """
    }

    private func widgetCode(_ widget: Widget, parent: String, ids: [UUID: String]) -> [String] {
        let id = ids[widget.id]!
        let kind = widget.kind
        let feature = Self.featureFlag(for: kind)
        let propertyCode = properties(for: widget, id: id)
        let populatedTiles = kind == .tileView ? Set(widget.children.map(widget.tileIndex(for:))) : []
        let wrapsSwitch = widget.hasSwitchLabel
        let creationParent = wrapsSwitch ? "\(id)_parent" : parent
        var lines: [String] = []

        if wrapsSwitch {
            lines.append("lv_obj_t *\(creationParent) = \(parent);")
            lines += guarded("LV_USE_SWITCH && LV_USE_LABEL", [
                "\(creationParent) = lv_obj_create(\(parent));",
                "lv_obj_remove_style_all(\(creationParent));",
                "lv_obj_set_style_pad_all(\(creationParent), \(widget.contentPadding), LV_PART_MAIN);",
                "lv_obj_remove_flag(\(creationParent), LV_OBJ_FLAG_CLICKABLE);",
                "lv_obj_remove_flag(\(creationParent), LV_OBJ_FLAG_SCROLLABLE);",
                "lv_obj_set_size(\(creationParent), \(widget.width), \(widget.height));",
                "lv_obj_set_pos(\(creationParent), \(widget.x), \(widget.y));"
            ] + (widget.hidden ? ["lv_obj_add_flag(\(creationParent), LV_OBJ_FLAG_HIDDEN);"] : []))
        }

        if let feature {
            lines += guarded(feature, ["lv_obj_t *\(id) = \(kind.rawValue)_create(\(creationParent));"],
                            fallback: ["lv_obj_t *\(id) = lv_obj_create(\(parent));"])
        } else {
            lines = ["lv_obj_t *\(id) = lv_obj_create(\(parent));"]

            if kind != .container {
                lines.insert("/* Firmware setup required: \(kind.rawValue) placeholder. */", at: 0)
            }
        }
        if !widget.name.isEmpty {
            lines += guarded("LV_USE_OBJ_NAME", ["lv_obj_set_name_static(\(id), \(LVGLExportFiles.stringLiteral(widget.name)));"])
        }

        if kind == .container {
            lines += ["lv_obj_set_style_pad_all(\(id), 0, 0);", "lv_obj_set_style_border_width(\(id), 0, 0);",
                      "lv_obj_remove_flag(\(id), LV_OBJ_FLAG_SCROLLABLE);"]
        }

        if kind == .list {
            lines += ["lv_obj_set_style_pad_all(\(id), 0, 0);",
                      "lv_obj_set_style_pad_row(\(id), \(widget.listRowSpacing), 0);",
                      "lv_obj_set_style_border_width(\(id), 0, 0);",
                      "lv_obj_set_scroll_dir(\(id), LV_DIR_VER);"]
        }

        if kind == .button, let destination = widget.destinationScreenID, destination != screen.id,
           let callback = navigationCallbacks[destination] {
            lines += guarded("LV_USE_BUTTON", [
                "lv_obj_add_event_cb(\(id), \(callback), LV_EVENT_CLICKED, NULL);"
            ])
        }

        if kind == .button, widget.property("remove_border") == "true" {
            lines.append("lv_obj_set_style_border_width(\(id), 0, LV_PART_MAIN);")
        }

        if kind == .button, widget.property("remove_shadow") == "true" {
            lines.append("lv_obj_set_style_shadow_opa(\(id), LV_OPA_TRANSP, LV_PART_MAIN);")
        }

        if widget.padding != nil {
            let padding = "lv_obj_set_style_pad_all(\(id), \(widget.contentPadding), LV_PART_MAIN);"

            lines += wrapsSwitch ? guarded("!(LV_USE_SWITCH && LV_USE_LABEL)", [padding]) : [padding]
        }

        if let color = widget.background {
            lines += ["lv_obj_set_style_bg_color(\(id), \(colorCode(color)), 0);",
                      "lv_obj_set_style_bg_opa(\(id), LV_OPA_COVER, 0);"]
        } else if kind == .list || kind == .table {
            lines.append("lv_obj_set_style_bg_opa(\(id), LV_OPA_TRANSP, LV_PART_MAIN);")
        }

        lines += textStyles(for: widget, id: id)
        lines += primaryStyles(for: widget, id: id)

        if let radius = widget.radius {
            lines.append("lv_obj_set_style_radius(\(id), \(min(max(radius, 0), 4096)), 0);")
        }

        if widget.checked && kind.canCheck {
            lines.append("lv_obj_add_state(\(id), LV_STATE_CHECKED);")
        }

        if widget.hidden {
            lines.append("lv_obj_add_flag(\(id), LV_OBJ_FLAG_HIDDEN);")
        }

        if widget.disabled {
            lines.append("lv_obj_add_state(\(id), LV_STATE_DISABLED);")
        }

        for tile in populatedTiles.sorted() {
            lines.append("lv_obj_t *\(id)_tile_\(tile) = \(id);")
        }

        if let feature, !propertyCode.isEmpty {
            lines += guarded(feature, propertyCode)
        }

        lines += ["lv_obj_set_size(\(id), \(widget.width), \(widget.height));",
                  "lv_obj_set_pos(\(id), \(widget.x), \(widget.y));"]

        if widget.hasSwitchLabel {
            lines += switchLabel(for: widget, id: id, parent: creationParent)
        }

        if kind == .list {
            return lines + widget.listRows.flatMap { row in
                var child = row.widget
                child.x = 0
                child.y = row.y

                return widgetCode(child, parent: id, ids: ids)
            }
        }

        return lines + widget.children.flatMap { child in
            let parent = kind == .tileView ? "\(id)_tile_\(widget.tileIndex(for: child))" : id

            return widgetCode(child, parent: parent, ids: ids)
        }
    }

    private func switchLabel(for widget: Widget, id: String, parent: String) -> [String] {
        let label = "\(id)_label"
        let height = "LV_MIN(\(widget.contentHeight), lv_obj_get_style_text_font(\(label), LV_PART_MAIN)->line_height)"
        let trackX = widget.switchLabelOnLeft ? widget.switchLabelWidth + Widget.switchLabelGap : 0
        let labelX = widget.switchLabelOnLeft ? 0 : widget.switchTrackWidth + Widget.switchLabelGap

        return guarded("LV_USE_SWITCH && LV_USE_LABEL", [
            "lv_obj_set_pos(\(id), \(trackX), 0);",
            "lv_obj_set_size(\(id), \(widget.switchTrackWidth), \(widget.contentHeight));",
            "lv_obj_t *\(label) = lv_label_create(\(parent));",
            "lv_label_set_long_mode(\(label), LV_LABEL_LONG_MODE_DOTS);",
            "lv_label_set_text(\(label), \(LVGLExportFiles.stringLiteral(widget.switchLabel)));"
        ] + textStyles(for: widget, id: label) + [
            "lv_obj_set_size(\(label), \(widget.switchLabelWidth), \(height));",
            "lv_obj_align(\(label), LV_ALIGN_LEFT_MID, \(labelX), 0);"
        ])
    }

    private func textStyles(for widget: Widget, id: String, part: String = "LV_PART_MAIN",
                            colorOverride: Int? = nil) -> [String] {
        var lines: [String] = []

        if let color = colorOverride ?? style.textColor(for: widget) {
            lines.append("lv_obj_set_style_text_color(\(id), \(colorCode(color)), \(part));")
        }

        if let size = style.font(for: widget)?.rawValue {
            lines += guarded("LV_FONT_MONTSERRAT_\(size)", [
                "lv_obj_set_style_text_font(\(id), &lv_font_montserrat_\(size), \(part));"
            ])
        }

        return lines
    }

    private func primaryStyles(for widget: Widget, id: String) -> [String] {
        guard let primary = style.primaryColor else {
            return []
        }

        let color = colorCode(primary)

        switch widget.kind {
        case .button where widget.background == nil:
            return ["lv_obj_set_style_bg_color(\(id), \(color), LV_PART_MAIN);"]
        case .slider:
            return ["lv_obj_set_style_bg_color(\(id), \(color), LV_PART_INDICATOR);",
                    "lv_obj_set_style_bg_color(\(id), \(color), LV_PART_KNOB);"]
        case .bar:
            return ["lv_obj_set_style_bg_color(\(id), \(color), LV_PART_INDICATOR);"]
        case .toggle, .checkbox:
            return ["lv_obj_set_style_bg_color(\(id), \(color), LV_PART_INDICATOR | LV_STATE_CHECKED);"]
        case .arc:
            return ["lv_obj_set_style_arc_color(\(id), \(color), LV_PART_INDICATOR);",
                    "lv_obj_set_style_bg_color(\(id), \(color), LV_PART_KNOB);"]
        case .spinner:
            return ["lv_obj_set_style_arc_color(\(id), \(color), LV_PART_INDICATOR);"]
        default:
            return []
        }
    }

    private static func featureFlag(for kind: WidgetKind) -> String? {
        guard kind != .container, !kind.requiresFirmware else {
            return nil
        }

        return switch kind {
        case .animationImage: "LV_USE_ANIMIMG"
        case .spanGroup: "LV_USE_SPAN"
        default: "LV_USE_" + kind.rawValue.dropFirst(3).uppercased()
        }
    }

    private func guarded(_ condition: String, _ enabled: [String], fallback: [String] = []) -> [String] {
        ["#if \(condition)"] + enabled + (fallback.isEmpty ? [] : ["#else"] + fallback) + ["#endif"]
    }

    private func properties(for widget: Widget, id: String) -> [String] {
        let kind = widget.kind
        let value = numeric(min(max(widget.value, widget.range.lowerBound), widget.range.upperBound))
        let minValue = numeric(widget.minimum)
        let maxValue = numeric(widget.maximum)
        let text = LVGLExportFiles.stringLiteral(widget.text)

        switch kind {
        case .label:
            return ["lv_label_set_long_mode(\(id), LV_LABEL_LONG_MODE_\(widget.longMode.rawValue.uppercased()));",
                    "lv_label_set_text(\(id), \(text));"]
        case .button:
            return buttonLabel(for: widget, id: id, text: text)
        case .checkbox:
            return ["lv_checkbox_set_text(\(id), \(text));"]
        case .slider, .bar:
            return ["\(kind.rawValue)_set_range(\(id), \(minValue), \(maxValue));",
                    "\(kind.rawValue)_set_value(\(id), \(value), LV_ANIM_OFF);"]
        case .textArea:
            return ["lv_textarea_set_one_line(\(id), \(widget.oneLine));",
                    "lv_textarea_set_placeholder_text(\(id), \(LVGLExportFiles.stringLiteral(widget.placeholder)));",
                    "lv_textarea_set_text(\(id), \(text));"]
        case .led:
            return ["lv_led_set_color(\(id), \(colorCode(widget.color)));",
                    "lv_led_set_brightness(\(id), \(min(max(widget.brightness, 0), 255)));"]
        case .arc:
            return ["lv_arc_set_rotation(\(id), \(widget.property("rotation")));",
                    "lv_arc_set_mode(\(id), LV_ARC_MODE_\(widget.property("mode").uppercased()));",
                    "lv_arc_set_range(\(id), \(minValue), \(maxValue));", "lv_arc_set_value(\(id), \(value));"]
        case .buttonMatrix:
            let values = widget.lines(for: "map").map(LVGLExportFiles.stringLiteral)
            let map = (values + ["NULL"]).joined(separator: ", ")
            let lines = values.isEmpty ? [] : ["static const char * const \(id)_map[] = {\(map)};",
                                               "lv_buttonmatrix_set_map(\(id), \(id)_map);"]
            return lines + ["lv_buttonmatrix_set_one_checked(\(id), \(widget.property("one_checked")));"]
        case .calendar:
            return ["lv_calendar_set_month_shown(\(id), \(widget.property("shown_year")), \(widget.property("shown_month")));"]
        case .canvas:
            return ["/* Attach a draw buffer with lv_canvas_set_buffer before drawing. */"]
        case .chart:
            return chart(widget, id: id)
        case .dropdown, .roller:
            let values = widget.lines(for: "options")

            guard !values.isEmpty else {
                return []
            }

            let options = LVGLExportFiles.stringLiteral(values.joined(separator: "\n"))

            if kind == .dropdown {
                return ["lv_dropdown_set_options(\(id), \(options));", "lv_dropdown_set_selected(\(id), \(widget.selectedOption));"]
            }

            return ["lv_roller_set_options(\(id), \(options), LV_ROLLER_MODE_NORMAL);",
                    "lv_roller_set_selected(\(id), \(widget.selectedOption), LV_ANIM_OFF);"]
        case .image, .gif, .imageButton:
            return image(widget, id: id)
        case .keyboard:
            return ["lv_keyboard_set_mode(\(id), LV_KEYBOARD_MODE_\(widget.property("mode").uppercased()));",
                    "lv_keyboard_set_popovers(\(id), \(widget.property("popovers")));"]
        case .line:
            let points = widget.linePoints.map { "{\(Int($0.x)), \(Int($0.y))}" }
            let lines = points.isEmpty ? [] : ["static const lv_point_precise_t \(id)_points[] = {\(points.joined(separator: ", "))};",
                                               "lv_line_set_points(\(id), \(id)_points, \(points.count));"]
            return lines + ["lv_line_set_y_invert(\(id), \(widget.property("y_invert")));"]
        case .scale:
            return ["lv_scale_set_range(\(id), \(minValue), \(maxValue));",
                    "lv_scale_set_total_tick_count(\(id), \(widget.property("total_tick_count")));",
                    "lv_scale_set_major_tick_every(\(id), \(widget.property("major_tick_every")));",
                    "lv_scale_set_label_show(\(id), \(widget.property("label_show")));"]
        case .spanGroup:
            return ["lv_spangroup_set_overflow(\(id), LV_SPAN_OVERFLOW_\(widget.property("overflow").uppercased()));"] +
                widget.lines(for: "text").enumerated().flatMap { index, text in
                    ["lv_span_t *\(id)_span_\(index) = lv_spangroup_add_span(\(id));",
                     "if (\(id)_span_\(index) != NULL) lv_spangroup_set_span_text_static(\(id), \(id)_span_\(index), \(LVGLExportFiles.stringLiteral(text)));"]
                }
        case .spinbox:
            return ["lv_spinbox_set_digit_count(\(id), \(widget.property("digit_count")));",
                    "lv_spinbox_set_rollover(\(id), \(widget.property("rollover")));",
                    "lv_spinbox_set_range(\(id), \(numeric(widget.range.lowerBound)), \(numeric(widget.range.upperBound)));",
                    "lv_spinbox_set_value(\(id), \(value));"]
        case .spinner:
            return ["lv_spinner_set_anim_params(\(id), \(widget.property("anim_duration")), \(widget.property("arc_sweep")));"]
        case .table:
            return table(widget, id: id)
        case .tabView:
            return widget.lines(for: "tabs").map { "lv_tabview_add_tab(\(id), \(LVGLExportFiles.stringLiteral($0)));" }
        case .animationImage:
            return ["/* Set frames and duration in firmware before starting the animation. */"]
        case .arcLabel:
            let radius = min(widget.contentWidth, widget.contentHeight) * 45 / 100

            return [
                "lv_arclabel_set_text(\(id), \(text));",
                "lv_arclabel_set_radius(\(id), LV_MAX(\(radius), lv_obj_get_style_text_font(\(id), LV_PART_MAIN)->line_height + 1));",
                "lv_arclabel_set_dir(\(id), LV_ARCLABEL_DIR_CLOCKWISE);",
                "lv_arclabel_set_angle_start(\(id), 180);",
                "lv_arclabel_set_angle_size(\(id), 180);",
                "lv_arclabel_set_text_horizontal_align(\(id), LV_ARCLABEL_TEXT_ALIGN_CENTER);",
                "lv_arclabel_set_text_vertical_align(\(id), LV_ARCLABEL_TEXT_ALIGN_LEADING);"
            ]
        case .window:
            return ["lv_win_add_title(\(id), \(LVGLExportFiles.stringLiteral(widget.title)));"]
        case .messageBox:
            return ["lv_msgbox_add_title(\(id), \(LVGLExportFiles.stringLiteral(widget.title)));"]
        case .tileView:
            return tileView(widget, id: id)
        default:
            return []
        }
    }

    private func buttonLabel(for widget: Widget, id: String, text: String) -> [String] {
        let label = "\(id)_label"
        let alignment = widget.property("text_alignment").uppercased()
        let icons = [("left", widget.buttonLeadingIcon), ("right", widget.buttonTrailingIcon)]
        var lines = [
            "lv_obj_t *\(label) = lv_label_create(\(id));",
            "lv_label_set_text(\(label), \(text));",
            "lv_obj_center(\(label));"
        ] + textStyles(for: widget, id: label)

        if alignment != "CENTER" || icons.contains(where: { $0.1 != .none }) {
            lines += ["lv_obj_set_width(\(label), lv_pct(100));",
                      "lv_obj_set_style_text_align(\(label), LV_TEXT_ALIGN_\(alignment), LV_PART_MAIN);"]
        }

        for (side, icon) in icons where icon != .none {
            let iconID = "\(id)_\(side)_icon"

            lines += ["lv_obj_set_style_pad_\(side)(\(label), \(widget.buttonIconSlot), LV_PART_MAIN);",
                      "lv_obj_t *\(iconID) = lv_label_create(\(id));",
                      "lv_label_set_text(\(iconID), \(icon.lvglSymbol));"]
            if let color = style.textColor(for: widget) {
                lines.append("lv_obj_set_style_text_color(\(iconID), \(colorCode(color)), LV_PART_MAIN);")
            }
            lines += ["lv_obj_set_style_text_font(\(iconID), LV_FONT_DEFAULT, LV_PART_MAIN);",
                      "lv_obj_align(\(iconID), LV_ALIGN_\(side.uppercased())_MID, 0, 0);"]
        }

        return guarded("LV_USE_LABEL", lines)
    }

    private func tileView(_ widget: Widget, id: String) -> [String] {
        let rows = widget.tileRows
        let columns = widget.tileColumns
        let populatedTiles = Set(widget.children.map(widget.tileIndex(for:)))
        var lines = widget.padding == nil ? ["lv_obj_set_style_pad_all(\(id), 0, 0);"] : []

        for row in 0..<rows {
            for column in 0..<columns {
                let directions = [
                    column > 0 ? "LV_DIR_LEFT" : nil,
                    column + 1 < columns ? "LV_DIR_RIGHT" : nil,
                    row > 0 ? "LV_DIR_TOP" : nil,
                    row + 1 < rows ? "LV_DIR_BOTTOM" : nil
                ].compactMap { $0 }
                let mask = directions.isEmpty ? "LV_DIR_NONE" : directions.joined(separator: " | ")
                let tile = row * columns + column
                let assignment = populatedTiles.contains(tile) ? "\(id)_tile_\(tile) = " : ""

                lines.append("\(assignment)lv_tileview_add_tile(\(id), \(column), \(row), (lv_dir_t)(\(mask)));")
            }
        }

        return lines
    }

    private func chart(_ widget: Widget, id: String) -> [String] {
        let type = widget.property("type")
        let values = widget.chartValues.map { type == "stacked" ? max($0, 0) : $0 }
        let low = min(values.min() ?? 0, 0)
        let high = max(values.max() ?? 100, 100)
        let setup = ["lv_chart_set_type(\(id), LV_CHART_TYPE_\(type.uppercased()));"]

        guard !values.isEmpty else {
            return setup
        }

        let data = values.map(String.init).joined(separator: ", ")
        let setValues = type == "scatter"
            ? "lv_chart_set_series_values2(\(id), \(id)_series, \(id)_x, \(id)_values, \(values.count));"
            : "lv_chart_set_series_values(\(id), \(id)_series, \(id)_values, \(values.count));"
        let horizontal = type == "scatter" ? [
            "static const int32_t \(id)_x[] = {\(values.indices.map(String.init).joined(separator: ", "))};",
            "lv_chart_set_axis_range(\(id), LV_CHART_AXIS_PRIMARY_X, 0, \(max(1, values.count - 1)));"
        ] : []

        return setup + [
            "static const int32_t \(id)_values[] = {\(data)};",
            "lv_chart_set_point_count(\(id), \(values.count));",
            "lv_chart_set_axis_range(\(id), LV_CHART_AXIS_PRIMARY_Y, \(low), \(high));",
            "lv_chart_series_t *\(id)_series = lv_chart_add_series(\(id), \(colorCode(style.primaryColor ?? widget.color)), LV_CHART_AXIS_PRIMARY_Y);"
        ] + horizontal + ["if (\(id)_series != NULL) \(setValues)"]
    }

    private func image(_ widget: Widget, id: String) -> [String] {
        let source = widget.property("src")
        let setter = widget.kind == .imageButton
            ? "lv_imagebutton_set_src(\(id), LV_IMAGEBUTTON_STATE_RELEASED, NULL, \(id)_src, NULL);"
            : "\(widget.kind.rawValue)_set_src(\(id), \(id)_src);"
        guard !source.isEmpty else {
            return []
        }

        return ["const void *\(id)_src = \(resolver) != NULL ? \(resolver)(\(LVGLExportFiles.stringLiteral(source))) : NULL;",
                "if (\(id)_src != NULL) \(setter)"]
    }

    private func table(_ widget: Widget, id: String) -> [String] {
        let rows = widget.tableRows
        var lines = [
            "lv_obj_set_style_border_width(\(id), 0, LV_PART_MAIN);",
            "lv_obj_set_style_pad_all(\(id), \(widget.contentPadding), LV_PART_MAIN);",
            "lv_obj_set_style_pad_all(\(id), 4, LV_PART_ITEMS);"
        ] + textStyles(for: widget, id: id, part: "LV_PART_ITEMS", colorOverride: widget.cellTextColor)

        if let fill = widget.cellBackground ?? widget.background {
            lines += ["lv_obj_set_style_bg_color(\(id), \(colorCode(fill)), LV_PART_ITEMS);",
                      "lv_obj_set_style_bg_opa(\(id), LV_OPA_COVER, LV_PART_ITEMS);"]
        } else {
            lines.append("lv_obj_set_style_bg_opa(\(id), LV_OPA_TRANSP, LV_PART_ITEMS);")
        }

        guard let columns = rows.map(\.count).max() else {
            return lines
        }

        let width = max(columns, widget.contentWidth)
        lines += ["lv_table_set_row_count(\(id), \(rows.count));", "lv_table_set_column_count(\(id), \(columns));"]
        lines += (0..<columns).map { column in
            let columnWidth = width / columns + (column < width % columns ? 1 : 0)

            return "lv_table_set_column_width(\(id), \(column), \(columnWidth));"
        }

        return lines +
            rows.enumerated().flatMap { row, cells in
                cells.enumerated().map { column, text in
                    "lv_table_set_cell_value(\(id), \(row), \(column), \(LVGLExportFiles.stringLiteral(text)));"
                }
            }
    }

    private func colorCode(_ value: Int) -> String {
        String(format: "lv_color_hex(0x%06x)", value & 0xffffff)
    }

    private func numeric(_ value: Int) -> Int {
        min(max(value, -32768), 32767)
    }
}
