"""Compile designer YAML into the LVGL controller's C++ include and image files.

Usage: python3 generate_lvgl.py PROJECT.yaml OUTPUT/lvgl_layout.inc
Install PyYAML and Pillow in the build's Python environment.
"""
import json
import hashlib
import pathlib
import re
import sys
import yaml


EXPORT_WIDGETS = {
    "lv_" + widget: "LV_USE_" + widget.upper()
    for widget in (
        "animimg arc arclabel bar button buttonmatrix calendar canvas chart checkbox dropdown gif "
        "image imagebutton keyboard label led line list menu msgbox roller scale slider spinbox spinner "
        "switch table tabview textarea tileview win"
    ).split()
}
EXPORT_WIDGETS.update({
    "lv_spangroup": "LV_USE_SPAN",
    "lv_obj": None,
    "lv_3dtexture": None,
    "lv_lottie": None,
    "lv_ime_pinyin": None,
})

BUTTON_ICONS = {
    "chevron_left": "LV_SYMBOL_LEFT",
    "chevron_right": "LV_SYMBOL_RIGHT",
    "checkmark": "LV_SYMBOL_OK",
    "close": "LV_SYMBOL_CLOSE",
    "plus": "LV_SYMBOL_PLUS",
    "home": "LV_SYMBOL_HOME",
    "settings": "LV_SYMBOL_SETTINGS",
    "wifi": "LV_SYMBOL_WIFI",
}


def load_layout(path, stack=()):
    path = pathlib.Path(path).resolve()

    if path in stack:
        raise ValueError(f"Circular YAML include: {path}")

    class Loader(yaml.SafeLoader):
        pass

    def include(loader, node):
        relative = pathlib.Path(loader.construct_scalar(node))

        if relative.is_absolute():
            raise ValueError("YAML includes must use relative paths")

        return load_layout(path.parent / relative, (*stack, path))

    Loader.add_constructor("!include", include)

    return yaml.load(path.read_text(), Loader=Loader)


def compile_layout(source, image_assets=None):
    if image_assets is None:
        image_assets = {}

    ids = set()
    lines = []
    display_size = (400, 300)
    navigation_links = []
    page_variables = {}

    def mapping(value, allowed):
        if not isinstance(value, dict) or set(value) - set(allowed.split()):
            raise ValueError(f"Unsupported layout fields: {value!r}")

        return value

    def integer(value, low, high):
        if type(value) is not int or not low <= value <= high:
            raise ValueError(f"Expected integer in {low}..{high}: {value!r}")

        return value

    def string(value):
        if not isinstance(value, str):
            raise ValueError(f"Expected string: {value!r}")

        escaped = json.dumps(value, ensure_ascii=False)
        # C++ requires octal escapes for control characters written as Unicode by JSON.
        return re.sub(r"\\\\|\\u00([01][0-9a-f])",
                      lambda match: f"\\{int(match[1], 16):03o}" if match[1] else match[0], escaped)

    def identify(value, variable):
        string(value)

        if not value or value in ids:
            raise ValueError(f"Empty or duplicate id: {value!r}")

        ids.add(value)
        lines.append(f"objects_[{string(value)}] = {variable};")

    def emit_widgets(container, variable, prefix):
        widgets = container.get("widgets", [])

        if not isinstance(widgets, list):
            raise ValueError("widgets must be a list")

        for wi, widget in enumerate(widgets):
            mapping(widget, "label image row column page_menu")

            if len(widget) != 1:
                raise ValueError("Each widget must contain exactly one label, image, row, column, or page_menu")

            if "page_menu" in widget:
                menu = mapping(widget["page_menu"], "id x y width height menu_items")
                name = f"menu_{prefix}_{wi}"
                menu_id = string(menu["id"])
                x = integer(menu.get("x", 0), -400, 400)
                y = integer(menu.get("y", 0), -300, 300)
                width = integer(menu.get("width", 400), 1, 400)
                height = integer(menu.get("height", 216), 1, 300)
                items = menu.get("menu_items")

                if not isinstance(items, list) or not items:
                    raise ValueError("page_menu.menu_items must be a non-empty list")

                lines.append(f"auto *{name} = lv_obj_create({variable});")
                identify(menu["id"], name)
                lines.extend([
                    f"lv_obj_remove_style_all({name});",
                    f"lv_obj_set_pos({name}, {x}, {y});",
                    f"lv_obj_set_size({name}, {width}, {height});",
                    f"lv_obj_set_flex_flow({name}, LV_FLEX_FLOW_COLUMN);",
                    f"lv_obj_set_scroll_dir({name}, LV_DIR_VER);",
                    f"lv_obj_set_scrollbar_mode({name}, LV_SCROLLBAR_MODE_OFF);",
                    f"lv_obj_set_style_bg_color({name}, lv_color_hex(0xffffff), 0);",
                    f"lv_obj_set_style_bg_opa({name}, LV_OPA_COVER, 0);",
                    f"page_menus_[{menu_id}].root = {name};",
                ])

                for mi, item in enumerate(items):
                    mapping(item, "id text page")
                    destination = item["page"]
                    string(destination)

                    if destination not in page_ids:
                        raise ValueError(f"Unknown menu destination page: {destination!r}")

                    label = f"{name}_item_{mi}"
                    lines.append(f"auto *{label} = lv_label_create({name});")
                    identify(item["id"], label)
                    lines.extend([
                        f"lv_label_set_text({label}, {string(item['text'])});",
                        f"lv_obj_set_width({label}, LV_PCT(100));",
                        f"lv_obj_set_style_pad_all({label}, 12, 0);",
                        f"page_menus_[{menu_id}].items.push_back({{{label}, {string(destination)}}});",
                    ])

                lines.append(f"selectPageMenuItem({menu_id}, 0);")

                continue

            if "row" in widget or "column" in widget:
                kind = "row" if "row" in widget else "column"
                row = mapping(widget[kind], "id x y width height widgets main_align cross_align gap align")
                name = f"row_{prefix}_{wi}"
                lines.append(f"auto *{name} = lv_obj_create({variable});")
                identify(row["id"], name)
                x = integer(row.get("x", 0), -400, 400)
                y = integer(row.get("y", 0), -300, 300)
                width = integer(row.get("width", 400), 1, 400)
                height = integer(row.get("height", 64), 1, 300)
                main_align = row.get("main_align", "SPACE_BETWEEN" if kind == "row" else "START")

                if main_align not in ("START", "CENTER", "END", "SPACE_BETWEEN", "SPACE_AROUND", "SPACE_EVENLY"):
                    raise ValueError(f"Unsupported main_align: {main_align!r}")

                gap = integer(row.get("gap", 0), 0, 400)
                cross_align = row.get("cross_align", "CENTER" if kind == "row" else "START")

                if cross_align not in ("START", "CENTER", "END"):
                    raise ValueError(f"Unsupported cross_align: {cross_align!r}")

                align = row.get("align")

                if align is not None and align not in ("TOP_LEFT", "TOP_RIGHT", "BOTTOM_LEFT", "BOTTOM_RIGHT", "CENTER"):
                    raise ValueError(f"Unsupported container align: {align!r}")

                lines.extend([
                    f"lv_obj_remove_style_all({name});",
                    f"lv_obj_set_pos({name}, {x}, {y});",
                    f"lv_obj_set_size({name}, {width}, {height});",
                    f"lv_obj_remove_flag({name}, LV_OBJ_FLAG_SCROLLABLE);",
                    f"lv_obj_set_flex_flow({name}, LV_FLEX_FLOW_{kind.upper()});",
                    f"lv_obj_set_flex_align({name}, LV_FLEX_ALIGN_{main_align}, LV_FLEX_ALIGN_{cross_align}, LV_FLEX_ALIGN_{cross_align});",
                    f"lv_obj_set_style_pad_{'column' if kind == 'row' else 'row'}({name}, {gap}, 0);",
                ])

                if align is not None:
                    lines.append(f"lv_obj_align({name}, LV_ALIGN_{align}, {x}, {y});")

                emit_widgets(row, name, f"{prefix}_{wi}")

                continue

            if "image" in widget:
                image = mapping(widget["image"], "id src x y width height align repeat_delay_ms")
                src = image["src"]

                if (not isinstance(src, str) or pathlib.PurePath(src).name != src
                        or "/" in src or "\\" in src or not src.lower().endswith((".png", ".gif"))):
                    raise ValueError("Image src must be a PNG or GIF filename inside main/assets")

                asset_key = src

                if "width" in image or "height" in image:
                    if "width" not in image or "height" not in image:
                        raise ValueError("Image sizing requires both width and height")

                    width = integer(image["width"], 1, 400)
                    height = integer(image["height"], 1, 300)
                    asset_key = (src, width, height)

                symbol = "ui_image_" + hashlib.sha256(str(asset_key).encode()).hexdigest()[:16]
                image_assets[asset_key] = symbol
                name = f"image_{prefix}_{wi}"
                x = integer(image.get("x", 0), -400, 400)
                y = integer(image.get("y", 0), -300, 300)
                animated = src.lower().endswith(".gif")
                repeat_delay = integer(image.get("repeat_delay_ms", 0), 0, 60000)

                if not animated and "repeat_delay_ms" in image:
                    raise ValueError("repeat_delay_ms requires a GIF image")

                if animated:
                    lines.append(f"auto *{name} = createAnimatedImage({variable}, &{symbol}, {repeat_delay});")
                else:
                    lines.append(f"auto *{name} = lv_image_create({variable});")
                    lines.append(f"lv_image_set_src({name}, &{symbol});")

                if "id" in image:
                    identify(image["id"], name)

                align = image.get("align")

                if align is not None:
                    if align not in ("TOP_LEFT", "TOP_RIGHT", "BOTTOM_LEFT", "BOTTOM_RIGHT", "CENTER"):
                        raise ValueError(f"Unsupported image align: {align!r}")

                    lines.append(f"lv_obj_align({name}, LV_ALIGN_{align}, {x}, {y});")
                else:
                    lines.append(f"lv_obj_set_pos({name}, {x}, {y});")

                continue

            label = mapping(widget["label"], "id x y text text_color text_font")
            name = f"label_{prefix}_{wi}"
            lines.append(f"auto *{name} = lv_label_create({variable});")
            identify(label["id"], name)
            x = integer(label.get("x", 0), -400, 400)
            y = integer(label.get("y", 0), -300, 300)
            color = integer(label.get("text_color", 0), 0, 0xFFFFFF)
            lines.extend([
                f"lv_label_set_text({name}, {string(label.get('text', ''))});",
                f"lv_obj_set_pos({name}, {x}, {y});",
                f"lv_obj_set_style_text_color({name}, lv_color_hex({color}), 0);",
            ])

            if "text_font" in label:
                font = label["text_font"]

                if font in ("digital_7_64", "ui_sans_14", "ui_sans_18"):
                    lines.append(f"lv_obj_set_style_text_font({name}, &lv_font_{font}, 0);")

                    continue

                supported_fonts = {f"montserrat_{size}" for size in range(8, 49, 2)}

                if not isinstance(font, str) or font not in supported_fonts:
                    raise ValueError(f"Unsupported text_font: {font!r}; use montserrat_8 through montserrat_48 (even sizes) or digital_7_64, ui_sans_14, ui_sans_18")

                option = f"LV_FONT_{font.upper()}"
                lines.extend([
                    f"#if {option}",
                    f"lv_obj_set_style_text_font({name}, &lv_font_{font}, 0);",
                    "#else",
                    f'#error "Enable CONFIG_{option}=y in sdkconfig to use text_font: {font}"',
                    "#endif",
                ])

    def emit_export_widgets(widgets, parent, prefix, style, links, textareas, button_links, row_spacing=None):
        if not isinstance(widgets, list):
            raise ValueError("Exported widgets must be a list")

        def enum(value, choices):
            if value not in choices:
                raise ValueError(f"Unsupported option: {value!r}")

            return value.upper()

        def font_style(target, font, part="LV_PART_MAIN"):
            if font is not None:
                size = integer(font, 8, 48)

                if size % 2:
                    raise ValueError("Montserrat font size must be even")

                lines.extend([
                    f"#if LV_FONT_MONTSERRAT_{size}",
                    f"lv_obj_set_style_text_font({target}, &lv_font_montserrat_{size}, {part});",
                    "#endif",
                ])

        row_y = 0

        for index, widget in enumerate(widgets):
            name = f"export_{prefix}_{index}"
            kind = widget["kind"]

            if kind not in EXPORT_WIDGETS:
                raise ValueError(f"Unsupported exported widget kind: {kind!r}")

            width = integer(widget["width"], 1, 4096)
            height = integer(widget["height"], 1, 4096)
            padding = widget.get("padding")
            inset = min(integer(padding, 0, 4096), (min(width, height) - 1) // 2) if padding is not None else 0
            content_width = width - 2 * inset
            content_height = height - 2 * inset
            x = integer(widget["x"], -4096, 4096)
            y = integer(widget["y"], -4096, 4096)
            if row_spacing is not None:
                x, y = 0, row_y
                if not widget.get("hidden", False):
                    row_y += height + row_spacing

            props = widget.get("properties", {})
            children = widget.get("children", [])

            if not isinstance(props, dict) or any(not isinstance(value, str) for value in props.values()):
                raise ValueError("Exported widget properties must map names to strings")

            def property_int(key, default, low, high):
                return integer(int(props.get(key, default)), low, high)

            if kind == "lv_tileview":
                tile_rows = property_int("rows", 1, 1, 8)
                tile_columns = property_int("columns", 1, 1, 8)
                child_tiles = [
                    min(max(0, child.get("tileRow", 0)), tile_rows - 1) * tile_columns
                    + min(max(0, child.get("tileColumn", 0)), tile_columns - 1)
                    for child in children
                ]
                populated_tiles = set(child_tiles)

            def property_bool(key, default):
                value = props.get(key, default)

                if value not in ("true", "false"):
                    raise ValueError(f"{key} must be true or false")

                return value

            def items(key, default=""):
                return [item.strip() for item in props.get(key, default).splitlines() if item.strip()][:256]

            def asset(source, extensions):
                if (not isinstance(source, str) or pathlib.PurePath(source).name != source
                        or "/" in source or "\\" in source or not source.lower().endswith(extensions)):
                    raise ValueError("Image src must be a supported filename inside main/assets")

                key = (source, min(width, display_size[0]), min(height, display_size[1]))
                symbol = "ui_image_" + hashlib.sha256(str(key).encode()).hexdigest()[:16]
                image_assets[key] = symbol

                return symbol

            feature = EXPORT_WIDGETS[kind]
            creation_parent = parent
            label_text = " ".join(props.get("label", "").splitlines()).strip() if kind == "lv_switch" else ""
            gap = 6
            track_width = min(46, max(1, (content_width - gap) // 2))
            label_width = content_width - track_width - gap
            has_switch_label = bool(label_text) and label_width > 0
            label_on_left = has_switch_label and props.get("label_position") == "left"

            wraps_switch = has_switch_label

            if wraps_switch:
                creation_parent = f"{name}_parent"
                lines.extend([
                    f"auto *{creation_parent} = {parent};",
                    "#if LV_USE_SWITCH && LV_USE_LABEL",
                    f"{creation_parent} = lv_obj_create({parent});",
                    f"lv_obj_remove_style_all({creation_parent});",
                    f"lv_obj_set_style_pad_all({creation_parent}, {inset}, LV_PART_MAIN);",
                    f"lv_obj_remove_flag({creation_parent}, LV_OBJ_FLAG_CLICKABLE);",
                    f"lv_obj_remove_flag({creation_parent}, LV_OBJ_FLAG_SCROLLABLE);",
                    f"lv_obj_set_size({creation_parent}, {width}, {height});",
                    f"lv_obj_set_pos({creation_parent}, {x}, {y});",
                ])
                if widget.get("hidden", False):
                    lines.append(f"lv_obj_add_flag({creation_parent}, LV_OBJ_FLAG_HIDDEN);")
                lines.append("#endif")

            source = props.get("src", "")
            animated = (kind == "lv_gif" and bool(source)
                        or kind == "lv_image" and source.lower().endswith(".gif"))

            if animated:
                symbol = asset(source, (".gif",))
                lines.append(f"auto *{name} = createAnimatedImage({parent}, &{symbol}, 0);")
                feature = None
            elif feature:
                lines.extend([f"#if {feature}", f"auto *{name} = {kind}_create({creation_parent});",
                              "#else", f"auto *{name} = lv_obj_create({parent});", "#endif"])
            else:
                if kind != "lv_obj":
                    lines.append(f"// {kind} requires firmware setup; reserve its layout position.")

                lines.append(f"auto *{name} = lv_obj_create({parent});")

            object_id = widget.get("name") or widget.get("id")

            if object_id:
                identify(object_id, name)

            if kind == "lv_textarea" and object_id:
                textareas[object_id] = name

            if kind == "lv_keyboard" and props.get("textarea"):
                links.append((name, props["textarea"]))

            text = string(widget.get("text", ""))
            text_color = integer(widget.get("textColor", style.get("textColor", 0xffffff)), 0, 0xffffff)
            primary = integer(style.get("primaryColor", 0x00afad), 0, 0xffffff)
            background = widget.get("background")

            if background is not None:
                integer(background, 0, 0xffffff)
                lines.extend([f"lv_obj_set_style_bg_color({name}, lv_color_hex({background}), LV_PART_MAIN);",
                              f"lv_obj_set_style_bg_opa({name}, LV_OPA_COVER, LV_PART_MAIN);"])
            elif kind in ("lv_list", "lv_table"):
                lines.append(f"lv_obj_set_style_bg_opa({name}, LV_OPA_TRANSP, LV_PART_MAIN);")

            if "radius" in widget:
                radius = integer(widget["radius"], 0, 4096)
                lines.append(f"lv_obj_set_style_radius({name}, {radius}, LV_PART_MAIN);")

            if kind == "lv_obj":
                lines.extend([f"lv_obj_set_style_pad_all({name}, 0, LV_PART_MAIN);",
                              f"lv_obj_set_style_border_width({name}, 0, LV_PART_MAIN);",
                              f"lv_obj_remove_flag({name}, LV_OBJ_FLAG_SCROLLABLE);"])

            if kind == "lv_list":
                list_spacing = property_int("row_spacing", 0, 0, 4096)
                lines.extend([f"lv_obj_set_style_pad_all({name}, 0, LV_PART_MAIN);",
                              f"lv_obj_set_style_pad_row({name}, {list_spacing}, LV_PART_MAIN);",
                              f"lv_obj_set_style_border_width({name}, 0, LV_PART_MAIN);",
                              f"lv_obj_set_scroll_dir({name}, LV_DIR_VER);"])

            if kind == "lv_button" and property_bool("remove_border", "false") == "true":
                lines.append(f"lv_obj_set_style_border_width({name}, 0, LV_PART_MAIN);")

            if kind == "lv_button" and property_bool("remove_shadow", "false") == "true":
                lines.append(f"lv_obj_set_style_shadow_opa({name}, LV_OPA_TRANSP, LV_PART_MAIN);")

            if padding is not None:
                padding_line = f"lv_obj_set_style_pad_all({name}, {inset}, LV_PART_MAIN);"
                if wraps_switch:
                    lines.extend(["#if !(LV_USE_SWITCH && LV_USE_LABEL)", padding_line, "#endif"])
                else:
                    lines.append(padding_line)

            lines.append(f"lv_obj_set_style_text_color({name}, lv_color_hex({text_color}), LV_PART_MAIN);")
            font = widget.get("font", style.get("font"))
            font_style(name, font)

            if widget.get("hidden", False):
                lines.append(f"lv_obj_add_flag({name}, LV_OBJ_FLAG_HIDDEN);")

            if widget.get("disabled", False):
                lines.append(f"lv_obj_add_state({name}, LV_STATE_DISABLED);")

            if kind in ("lv_checkbox", "lv_switch") and widget.get("checked", False):
                lines.append(f"lv_obj_add_state({name}, LV_STATE_CHECKED);")

            if kind == "lv_tileview":
                for tile in sorted(populated_tiles):
                    lines.append(f"auto *{name}_tile_{tile} = {name};")

            if feature:
                lines.append(f"#if {feature}")
                minimum = integer(widget.get("minimum", 0), -32768, 32767)
                maximum = integer(widget.get("maximum", 100), -32768, 32767)
                value = integer(widget.get("value", 50), -32768, 32767)
                value = min(max(value, min(minimum, maximum)), max(minimum, maximum))

                def call(api, *args):
                    suffix = ", " + ", ".join(map(str, args)) if args else ""
                    lines.append(f"{api}({name}{suffix});")

                if kind == "lv_label":
                    mode = enum(widget.get("longMode", "wrap"), ("wrap", "dots", "clip", "scroll", "scroll_circular"))
                    call("lv_label_set_long_mode", f"LV_LABEL_LONG_MODE_{mode}")
                    call("lv_label_set_text", text)
                elif kind == "lv_arclabel":
                    call("lv_arclabel_set_text", text)
                    radius = min(content_width, content_height) * 45 // 100
                    call("lv_arclabel_set_radius", f"LV_MAX({radius}, lv_obj_get_style_text_font({name}, LV_PART_MAIN)->line_height + 1)")
                    call("lv_arclabel_set_dir", "LV_ARCLABEL_DIR_CLOCKWISE")
                    call("lv_arclabel_set_text_vertical_align", "LV_ARCLABEL_TEXT_ALIGN_LEADING")
                    call("lv_arclabel_set_angle_start", 180)
                    call("lv_arclabel_set_angle_size", 180)
                    call("lv_arclabel_set_text_horizontal_align", "LV_ARCLABEL_TEXT_ALIGN_CENTER")
                elif kind == "lv_button":
                    if background is None:
                        call("lv_obj_set_style_bg_color", f"lv_color_hex({primary})", "LV_PART_MAIN")

                    lines.extend([
                        "#if LV_USE_LABEL",
                        f"auto *{name}_label = lv_label_create({name});",
                        f"lv_label_set_text({name}_label, {text});",
                        f"lv_obj_set_style_text_color({name}_label, lv_color_hex({text_color}), LV_PART_MAIN);",
                    ])
                    font_style(f"{name}_label", font)
                    alignment = props.get("text_alignment", "center")
                    if alignment not in ("left", "center", "right"):
                        alignment = "center"
                    icons = (
                        ("left", BUTTON_ICONS.get(props.get("leading_icon"))),
                        ("right", BUTTON_ICONS.get(props.get("trailing_icon"))),
                    )
                    lines.append(f"lv_obj_center({name}_label);")
                    if alignment != "center" or any(icon for _, icon in icons):
                        lines.extend([
                            f"lv_obj_set_width({name}_label, lv_pct(100));",
                            f"lv_obj_set_style_text_align({name}_label, LV_TEXT_ALIGN_{alignment.upper()}, LV_PART_MAIN);",
                        ])
                    for side, icon in icons:
                        if icon is None:
                            continue

                        icon_name = f"{name}_{side}_icon"
                        slot = min(20, content_width // 3)
                        lines.extend([
                            f"lv_obj_set_style_pad_{side}({name}_label, {slot}, LV_PART_MAIN);",
                            f"auto *{icon_name} = lv_label_create({name});",
                            f"lv_label_set_text({icon_name}, {icon});",
                            f"lv_obj_set_style_text_color({icon_name}, lv_color_hex({text_color}), LV_PART_MAIN);",
                            f"lv_obj_set_style_text_font({icon_name}, LV_FONT_DEFAULT, LV_PART_MAIN);",
                            f"lv_obj_align({icon_name}, LV_ALIGN_{side.upper()}_MID, 0, 0);",
                        ])
                    lines.append("#endif")
                elif kind in ("lv_checkbox", "lv_switch"):
                    call("lv_obj_set_style_bg_color", f"lv_color_hex({primary})", "static_cast<lv_style_selector_t>(LV_PART_INDICATOR) | LV_STATE_CHECKED")

                    if kind == "lv_checkbox":
                        call("lv_checkbox_set_text", text)
                elif kind in ("lv_bar", "lv_slider", "lv_arc", "lv_scale", "lv_spinbox"):
                    if kind in ("lv_arc", "lv_scale", "lv_spinbox"):
                        minimum, maximum = sorted((minimum, maximum))

                    if kind == "lv_spinbox":
                        call("lv_spinbox_set_digit_count", property_int("digit_count", 5, 1, 10))
                        call("lv_spinbox_set_rollover", property_bool("rollover", "false"))

                    call(f"{kind}_set_range", minimum, maximum)

                    if kind in ("lv_arc", "lv_spinbox"):
                        call(f"{kind}_set_value", value)
                    elif kind != "lv_scale":
                        call(f"{kind}_set_value", value, "LV_ANIM_OFF")

                    if kind in ("lv_bar", "lv_slider"):
                        call("lv_obj_set_style_bg_color", f"lv_color_hex({primary})", "LV_PART_INDICATOR")

                    if kind in ("lv_arc", "lv_slider"):
                        call("lv_obj_set_style_bg_color", f"lv_color_hex({primary})", "LV_PART_KNOB")

                    if kind == "lv_arc":
                        mode = enum(props.get("mode", "normal"), ("normal", "symmetrical", "reverse"))
                        call("lv_arc_set_mode", f"LV_ARC_MODE_{mode}")
                        call("lv_arc_set_rotation", property_int("rotation", 0, 0, 359))
                        call("lv_obj_set_style_arc_color", f"lv_color_hex({primary})", "LV_PART_INDICATOR")

                    if kind == "lv_scale":
                        call("lv_scale_set_total_tick_count", property_int("total_tick_count", 11, 2, 100))
                        call("lv_scale_set_major_tick_every", property_int("major_tick_every", 5, 1, 100))
                        call("lv_scale_set_label_show", property_bool("label_show", "true"))
                elif kind == "lv_textarea":
                    call("lv_textarea_set_one_line", "true" if widget.get("oneLine", False) else "false")
                    call("lv_textarea_set_placeholder_text", string(widget.get("placeholder", "")))
                    call("lv_textarea_set_text", text)
                elif kind == "lv_led":
                    call("lv_led_set_color", f"lv_color_hex({integer(widget.get('color', 0x378afa), 0, 0xffffff)})")
                    call("lv_led_set_brightness", integer(widget.get("brightness", 255), 0, 255))
                elif kind == "lv_buttonmatrix":
                    labels = items("map", "One\nTwo\nThree")

                    if labels:
                        values = ", ".join([*map(string, labels), "nullptr"])
                        lines.append(f"static const char *const {name}_map[] = {{{values}}};")
                        call("lv_buttonmatrix_set_map", f"{name}_map")

                    call("lv_buttonmatrix_set_one_checked", property_bool("one_checked", "false"))
                elif kind == "lv_calendar":
                    call("lv_calendar_set_month_shown", property_int("shown_year", 2026, 1900, 2100),
                         property_int("shown_month", 1, 1, 12))
                elif kind in ("lv_dropdown", "lv_roller"):
                    options = items("options", "Option 1\nOption 2\nOption 3")

                    if options:
                        selected = min(property_int("selected", 0, 0, 255), len(options) - 1)
                        mode = ("LV_ROLLER_MODE_NORMAL",) if kind == "lv_roller" else ()
                        anim = ("LV_ANIM_OFF",) if kind == "lv_roller" else ()
                        call(f"{kind}_set_options", string("\n".join(options)), *mode)
                        call(f"{kind}_set_selected", selected, *anim)
                elif kind in ("lv_image", "lv_imagebutton") and source:
                    symbol = asset(source, (".png",))

                    if kind == "lv_image":
                        call("lv_image_set_src", f"&{symbol}")
                    else:
                        call("lv_imagebutton_set_src", "LV_IMAGEBUTTON_STATE_RELEASED", "nullptr", f"&{symbol}", "nullptr")
                elif kind == "lv_keyboard":
                    mode = enum(props.get("mode", "text_lower"), ("text_lower", "text_upper", "text_arabic", "special", "number"))
                    call("lv_keyboard_set_mode", f"LV_KEYBOARD_MODE_{mode}")
                    call("lv_keyboard_set_popovers", property_bool("popovers", "false"))
                elif kind == "lv_line":
                    points = re.findall(r"\(\s*(-?\d+)\s+(-?\d+)\s*\)", props.get("points", "(0 36) (52 6) (104 38)"))[:256]

                    if points:
                        data = ", ".join(f"{{{integer(int(px), -4096, 4096)}, {integer(int(py), -4096, 4096)}}}" for px, py in points)
                        lines.append(f"static const lv_point_precise_t {name}_points[] = {{{data}}};")
                        call("lv_line_set_points", f"{name}_points", len(points))

                    call("lv_line_set_y_invert", property_bool("y_invert", "false"))
                elif kind == "lv_chart":
                    chart_type = enum(props.get("type", "line"), ("line", "bar", "stacked", "scatter"))
                    values = [int(item) for item in props.get("values", "20,58,36,78,56,94").split(",")
                              if re.fullmatch(r"[+-]?\d+", item.strip())][:256]
                    values = [min(32767, max(0 if chart_type == "STACKED" else -32768, item)) for item in values]
                    call("lv_chart_set_type", f"LV_CHART_TYPE_{chart_type}")

                    if values:
                        lines.append(f"static const int32_t {name}_values[] = {{{', '.join(map(str, values))}}};")
                        call("lv_chart_set_point_count", len(values))
                        call("lv_chart_set_axis_range", "LV_CHART_AXIS_PRIMARY_Y", min(0, min(values)), max(100, max(values)))
                        lines.append(f"auto *{name}_series = lv_chart_add_series({name}, lv_color_hex({primary}), LV_CHART_AXIS_PRIMARY_Y);")

                        if chart_type == "SCATTER":
                            lines.append(f"static const int32_t {name}_xs[] = {{{', '.join(map(str, range(len(values))))}}};")
                            call("lv_chart_set_axis_range", "LV_CHART_AXIS_PRIMARY_X", 0, max(1, len(values) - 1))
                            call("lv_chart_set_series_values2", f"{name}_series", f"{name}_xs", f"{name}_values", len(values))
                        else:
                            call("lv_chart_set_series_values", f"{name}_series", f"{name}_values", len(values))
                elif kind == "lv_spangroup":
                    overflow = enum(props.get("overflow", "clip"), ("clip", "ellipsis"))
                    call("lv_spangroup_set_overflow", f"LV_SPAN_OVERFLOW_{overflow}")

                    for span in items("text", "Sample text"):
                        lines.append(f"lv_spangroup_set_span_text_static({name}, lv_spangroup_add_span({name}), {string(span)});")
                elif kind == "lv_spinner":
                    call("lv_spinner_set_anim_params", property_int("anim_duration", 1000, 1, 60000),
                         property_int("arc_sweep", 270, 180, 360))
                    call("lv_obj_set_style_arc_color", f"lv_color_hex({primary})", "LV_PART_INDICATOR")
                elif kind == "lv_table":
                    rows = [row.split("|")[:16] for row in items("cells", "Name | Value\nTemperature | 25°")[:32]]
                    cell_background = widget.get("cellBackground", background)
                    cell_text = integer(widget.get("cellTextColor", text_color), 0, 0xffffff)
                    call("lv_obj_set_style_border_width", 0, "LV_PART_MAIN")
                    call("lv_obj_set_style_pad_all", inset, "LV_PART_MAIN")
                    call("lv_obj_set_style_pad_all", 4, "LV_PART_ITEMS")
                    call("lv_obj_set_style_text_color", f"lv_color_hex({cell_text})", "LV_PART_ITEMS")
                    font_style(name, font, "LV_PART_ITEMS")

                    if cell_background is None:
                        call("lv_obj_set_style_bg_opa", "LV_OPA_TRANSP", "LV_PART_ITEMS")
                    else:
                        fill = integer(cell_background, 0, 0xffffff)
                        call("lv_obj_set_style_bg_color", f"lv_color_hex({fill})", "LV_PART_ITEMS")
                        call("lv_obj_set_style_bg_opa", "LV_OPA_COVER", "LV_PART_ITEMS")

                    if rows:
                        columns = max(map(len, rows))
                        column_width, remainder = divmod(max(columns, content_width), columns)
                        call("lv_table_set_row_count", len(rows))
                        call("lv_table_set_column_count", columns)

                        for column in range(columns):
                            call("lv_table_set_column_width", column, column_width + (column < remainder))

                        for row, cells in enumerate(rows):
                            for column, cell in enumerate(cells):
                                call("lv_table_set_cell_value", row, column, string(cell.strip()))
                elif kind == "lv_tabview":
                    for tab in items("tabs", "Overview\nDetails"):
                        call("lv_tabview_add_tab", string(tab))
                elif kind == "lv_tileview":
                    if padding is None:
                        call("lv_obj_set_style_pad_all", 0, 0)
                    for row in range(tile_rows):
                        for column in range(tile_columns):
                            neighbors = (
                                (column > 0, "LV_DIR_LEFT"),
                                (column + 1 < tile_columns, "LV_DIR_RIGHT"),
                                (row > 0, "LV_DIR_TOP"),
                                (row + 1 < tile_rows, "LV_DIR_BOTTOM"),
                            )
                            mask = " | ".join(direction for exists, direction in neighbors if exists) or "LV_DIR_NONE"
                            tile = row * tile_columns + column
                            assignment = f"{name}_tile_{tile} = " if tile in populated_tiles else ""
                            lines.append(f"{assignment}lv_tileview_add_tile({name}, {column}, {row}, (lv_dir_t)({mask}));")
                elif kind in ("lv_win", "lv_msgbox"):
                    api = "lv_win_add_title" if kind == "lv_win" else "lv_msgbox_add_title"
                    call(api, string(widget.get("name") or widget.get("text") or kind))
                elif kind == "lv_canvas":
                    lines.append("// Attach a draw buffer in firmware before drawing on this canvas.")
                elif kind == "lv_animimg":
                    lines.append("// Set animation frames and duration in firmware before starting.")

                lines.append("#endif")

            lines.extend([f"lv_obj_set_size({name}, {width}, {height});", f"lv_obj_set_pos({name}, {x}, {y});"])

            if has_switch_label:
                label = f"{name}_label"
                label_height = f"LV_MIN({content_height}, lv_obj_get_style_text_font({label}, LV_PART_MAIN)->line_height)"
                track_x = label_width + gap if label_on_left else 0
                label_x = 0 if label_on_left else track_width + gap
                lines.extend([
                    "#if LV_USE_SWITCH && LV_USE_LABEL",
                    f"lv_obj_set_pos({name}, {track_x}, 0);",
                    f"lv_obj_set_size({name}, {track_width}, {content_height});",
                    f"auto *{label} = lv_label_create({creation_parent});",
                    f"lv_label_set_long_mode({label}, LV_LABEL_LONG_MODE_DOTS);",
                    f"lv_label_set_text({label}, {string(label_text)});",
                    f"lv_obj_set_style_text_color({label}, lv_color_hex({text_color}), LV_PART_MAIN);",
                ])
                font_style(label, font)
                lines.extend([
                    f"lv_obj_set_size({label}, {label_width}, {label_height});",
                    f"lv_obj_align({label}, LV_ALIGN_LEFT_MID, {label_x}, 0);",
                    "#endif",
                ])

            if kind == "lv_button" and widget.get("destinationScreenID") is not None:
                destination = widget["destinationScreenID"]
                string(destination)
                button_links.append((name, destination.lower()))

            if kind == "lv_tileview":
                for child_index, (child, tile) in enumerate(zip(children, child_tiles)):
                    emit_export_widgets([child], f"{name}_tile_{tile}",
                                        f"{prefix}_{index}_{child_index}", style, links, textareas, button_links)
            else:
                emit_export_widgets(children, name, f"{prefix}_{index}", style, links, textareas, button_links,
                                    row_spacing=list_spacing if kind == "lv_list" else None)

    source = yaml.safe_load(source) if isinstance(source, str) else source
    exported = isinstance(source, dict) and "screens" in source

    if exported:
        export = mapping(source, "display id modified name screens storyBoard style version widgetStyles")

        if export["version"] != 1:
            raise ValueError(f"Unsupported layout export version: {export['version']!r}")

        display = mapping(export["display"], "depth width height shape")
        display_size = (integer(display["width"], 1, 4096), integer(display["height"], 1, 4096))

        if display["shape"] not in ("Rectangular", "Circular"):
            raise ValueError(f"Unsupported display shape: {display['shape']!r}")

        if display["shape"] == "Circular" and display_size[0] != display_size[1]:
            raise ValueError("A circular display must have equal width and height")

        if display["depth"] not in ("I1", "L8", "RGB565", "RGB888", "XRGB8888"):
            raise ValueError(f"Unsupported display color depth: {display['depth']!r}")

        style = mapping(export.get("style", {}), "primaryColor screenBackground textColor font")
        screens = export["screens"]

        if not isinstance(screens, list):
            raise ValueError("Exported screens must be a list")

        pages = []

        for index, screen in enumerate(screens):
            mapping(screen, "id name screenID widgets backgroundColor")
            page_id = screen.get("screenID") or screen.get("id") or screen.get("name")
            if "id" in screen:
                string(screen["id"])
                page_variables[screen["id"].lower()] = index
            pages.append({"id": page_id, "bg_color": screen.get("backgroundColor", style.get("screenBackground", 0xffffff)),
                          "widgets": screen.get("widgets", [])})

        source = {"lvgl": {"pages": pages}}

    root = mapping(source, "lvgl")
    ui = mapping(root["lvgl"], "update_when_display_idle pages")
    idle = ui.get("update_when_display_idle", True)

    if type(idle) is not bool:
        raise ValueError("update_when_display_idle must be boolean")

    lines.append(f"update_when_idle_ = {'true' if idle else 'false'};")
    pages = ui["pages"]

    if not isinstance(pages, list) or not pages:
        raise ValueError("At least one page is required")

    page_ids = set()

    for page in pages:
        mapping(page, "id bg_color pad_all scrollbar_mode widgets")
        string(page["id"])
        page_ids.add(page["id"])

    for index, page in enumerate(pages):
        mapping(page, "id bg_color pad_all scrollbar_mode widgets")
        variable = f"page_{index}"
        lines.append(f"auto *{variable} = lv_obj_create(nullptr);")
        identify(page["id"], variable)
        lines.append(f"pages_[{string(page['id'])}] = {variable};")
        color = integer(page.get("bg_color", 0xFFFFFF), 0, 0xFFFFFF)
        pad = integer(page.get("pad_all", 0), 0, 400)
        mode = page.get("scrollbar_mode", "OFF")

        if mode not in ("OFF", "ON", "AUTO", "ACTIVE"):
            raise ValueError(f"Invalid scrollbar mode: {mode}")

        lines.extend([
            f"lv_obj_set_style_bg_color({variable}, lv_color_hex({color}), 0);",
            f"lv_obj_set_style_bg_opa({variable}, LV_OPA_COVER, 0);",
            f"lv_obj_set_style_pad_all({variable}, {pad}, 0);",
            f"lv_obj_set_scrollbar_mode({variable}, LV_SCROLLBAR_MODE_{mode});",
        ])

        if exported:
            links, textareas, button_links = [], {}, []
            emit_export_widgets(page["widgets"], variable, str(index), style, links, textareas, button_links)

            navigation_links.extend((button, destination, index) for button, destination in button_links)

            for keyboard, target in links:
                if target in textareas:
                    lines.extend(["#if LV_USE_KEYBOARD && LV_USE_TEXTAREA",
                                  f"lv_keyboard_set_textarea({keyboard}, {textareas[target]});", "#endif"])
        else:
            emit_widgets(page, variable, str(index))

    for button, destination, source_page in navigation_links:
        target_page = page_variables.get(destination)

        if target_page is not None and target_page != source_page:
            lines.extend([
                "#if LV_USE_BUTTON",
                f"lv_obj_add_event_cb({button}, [](lv_event_t *event) {{",
                "    lv_screen_load(static_cast<lv_obj_t *>(lv_event_get_user_data(event)));",
                f"}}, LV_EVENT_CLICKED, page_{target_page});",
                "#endif",
            ])

    lines.append(f"lv_screen_load(page_0);")

    return "// Generated from the project YAML; do not edit.\n" + "\n".join(lines) + "\n"


def generate_images(assets, assets_dir, output_dir, max_size=(400, 300), fallback_dir=None):
    from PIL import Image, ImageSequence
    declarations = ['#pragma once', '#include "lvgl.h"',
                    'struct UiAnimationFrame { const lv_image_dsc_t *image; uint32_t duration_ms; };',
                    'struct UiAnimation { const UiAnimationFrame *frames; uint32_t count; };']
    definitions = ['#include "lvgl_images.h"']

    def emit_image(image, symbol):
        rgb = Image.new("RGB", image.size, "white")
        rgb.paste(image, mask=image.getchannel("A"))
        data = bytearray()
        pixels = rgb.tobytes()

        for offset in range(0, len(pixels), 3):
            red, green, blue = pixels[offset:offset + 3]
            value = ((red >> 3) << 11) | ((green >> 2) << 5) | (blue >> 3)
            data.extend((value & 255, value >> 8))

        declarations.append(f"extern const lv_image_dsc_t {symbol};")
        definitions.append(f"alignas(4) static const uint8_t {symbol}_pixels[] = {{")
        definitions.extend(",".join(f"0x{byte:02x}" for byte in data[i:i+32]) + ","
                           for i in range(0, len(data), 32))
        definitions.extend([
            "};", f"const lv_image_dsc_t {symbol} = [] {{",
            "lv_image_dsc_t image = {};",
            "image.header.magic = LV_IMAGE_HEADER_MAGIC;",
            "image.header.cf = LV_COLOR_FORMAT_RGB565;",
            f"image.header.w = {image.width}; image.header.h = {image.height};",
            f"image.header.stride = {image.width * 2};",
            f"image.data_size = sizeof({symbol}_pixels);",
            f"image.data = {symbol}_pixels;", "return image;", "}();",
        ])

    for asset_key, symbol in sorted(assets.items(), key=lambda item: str(item[0])):
        filename = asset_key[0] if isinstance(asset_key, tuple) else asset_key
        path = assets_dir / filename
        if not path.is_file() and fallback_dir is not None:
            path = fallback_dir / filename

        if not path.is_file():
            raise ValueError(f"Image not found: {path}")

        animated = filename.lower().endswith(".gif")

        with Image.open(path) as original:
            entries = []

            for index, frame in enumerate(ImageSequence.Iterator(original)):
                image = frame.convert("RGBA")

                if isinstance(asset_key, tuple):
                    image.thumbnail(asset_key[1:], Image.Resampling.LANCZOS)

                if not (0 < image.width <= max_size[0] and 0 < image.height <= max_size[1]):
                    raise ValueError(f"{filename}: image must fit the {max_size[0]}x{max_size[1]} display; resize it first")

                frame_symbol = f"{symbol}_frame_{index}" if animated else symbol
                emit_image(image, frame_symbol)

                if not animated:
                    break

                duration = max(20, int(frame.info.get("duration", 100)))
                entries.append(f"{{&{frame_symbol}, {duration}}}")

            if animated:
                declarations.append(f"extern const UiAnimation {symbol};")
                definitions.append(f"static const UiAnimationFrame {symbol}_frames[] = {{" +
                                   ",".join(entries) + "};")
                definitions.append(f"const UiAnimation {symbol} = {{{symbol}_frames, {len(entries)}}};")

    (output_dir / "lvgl_images.h").write_text("\n".join(declarations) + "\n")
    (output_dir / "lvgl_images.cpp").write_text("\n".join(definitions) + "\n")


if __name__ == "__main__":
    try:
        if len(sys.argv) != 3:
            sys.exit("Usage: python3 generate_lvgl.py PROJECT.yaml OUTPUT/lvgl_layout.inc")

        source = pathlib.Path(sys.argv[1])
        target = pathlib.Path(sys.argv[2])
        assets = {}
        layout = load_layout(source)
        output = compile_layout(layout, assets)
        max_size = ((layout["display"]["width"], layout["display"]["height"])
                    if "screens" in layout else (400, 300))
        assets_dir = source.parent / "assets"

        target.parent.mkdir(parents=True, exist_ok=True)
        generate_images(assets, assets_dir, target.parent, max_size,
                        fallback_dir=source.parent.parent / "assets")
        target.write_text(output)
    except (ValueError, KeyError, OSError, ImportError, yaml.YAMLError) as error:
        sys.exit(f"Invalid LVGL YAML: {error}")
