#import <Foundation/Foundation.h>
#include "lvgl.h"

typedef lv_obj_t *(*WidgetFactory)(lv_obj_t *);

typedef struct {
    __unsafe_unretained NSMutableArray<NSData *> *storage;
    __unsafe_unretained NSMutableDictionary<NSString *, NSValue *> *textAreas;
    __unsafe_unretained NSMutableArray<NSArray *> *keyboards;
    __unsafe_unretained NSDictionary<NSString *, NSString *> *assets;
    __unsafe_unretained NSMutableDictionary<NSString *, NSValue *> *images;
    NSNumber * __unsafe_unretained primaryColor;
} Layout;

static int number(NSDictionary *object, NSString *key)
{
    id value = object[key];
    return [value respondsToSelector:@selector(intValue)] ? [value intValue] : 0;
}

static NSString *string(NSDictionary *object, NSString *key)
{
    id value = object[key];
    return [value isKindOfClass:NSString.class] ? value : @"";
}

static const lv_font_t *font_for_size(int size)
{
    switch (size) {
        case 12: return &lv_font_montserrat_12;
        case 14: return &lv_font_montserrat_14;
        case 16: return &lv_font_montserrat_16;
        case 20: return &lv_font_montserrat_20;
        case 24: return &lv_font_montserrat_24;
        case 28: return &lv_font_montserrat_28;
        case 32: return &lv_font_montserrat_32;
        default: return NULL;
    }
}

static void text_style(lv_obj_t *object, NSNumber *color, const lv_font_t *font, lv_style_selector_t part)
{
    if (color != nil) {
        lv_obj_set_style_text_color(object, lv_color_hex(color.unsignedIntValue), part);
    }
    if (font != NULL) {
        lv_obj_set_style_text_font(object, font, part);
    }
}

static void background(lv_obj_t *object, NSNumber *color, lv_style_selector_t part)
{
    if (color != nil) {
        lv_obj_set_style_bg_color(object, lv_color_hex(color.unsignedIntValue), part);
        lv_obj_set_style_bg_opa(object, LV_OPA_COVER, part);
    }
}

static void primary_style(lv_obj_t *object, NSString *kind, NSDictionary *widget, NSNumber *primary)
{
    if (primary == nil) {
        return;
    }

    lv_color_t color = lv_color_hex(primary.unsignedIntValue);
    if ([kind isEqualToString:@"lv_button"] && widget[@"background"] == nil) {
        lv_obj_set_style_bg_color(object, color, LV_PART_MAIN);
    } else if ([kind isEqualToString:@"lv_slider"]) {
        lv_obj_set_style_bg_color(object, color, LV_PART_INDICATOR);
        lv_obj_set_style_bg_color(object, color, LV_PART_KNOB);
    } else if ([kind isEqualToString:@"lv_bar"]) {
        lv_obj_set_style_bg_color(object, color, LV_PART_INDICATOR);
    } else if ([kind isEqualToString:@"lv_switch"] || [kind isEqualToString:@"lv_checkbox"]) {
        lv_obj_set_style_bg_color(object, color, LV_PART_INDICATOR | LV_STATE_CHECKED);
    } else if ([kind isEqualToString:@"lv_arc"] || [kind isEqualToString:@"lv_spinner"]) {
        lv_obj_set_style_arc_color(object, color, LV_PART_INDICATOR);
        if ([kind isEqualToString:@"lv_arc"]) {
            lv_obj_set_style_bg_color(object, color, LV_PART_KNOB);
        }
    }
}

static WidgetFactory factory_for_kind(NSString *kind)
{
    static NSDictionary<NSString *, NSValue *> *factories;
    if (factories == nil) {
        // Only these constructors are reachable from a preview request.
        #define FACTORY(widget) @#widget: [NSValue valueWithPointer:widget##_create]
        factories = @{
            FACTORY(lv_label), FACTORY(lv_button), FACTORY(lv_checkbox), FACTORY(lv_switch),
            FACTORY(lv_slider), FACTORY(lv_bar), FACTORY(lv_textarea), FACTORY(lv_led),
            FACTORY(lv_animimg), FACTORY(lv_arc), FACTORY(lv_arclabel), FACTORY(lv_buttonmatrix),
            FACTORY(lv_calendar), FACTORY(lv_canvas), FACTORY(lv_chart), FACTORY(lv_dropdown),
            FACTORY(lv_gif), FACTORY(lv_image), FACTORY(lv_imagebutton), FACTORY(lv_keyboard),
            FACTORY(lv_line), FACTORY(lv_list), FACTORY(lv_menu), FACTORY(lv_msgbox),
            FACTORY(lv_roller), FACTORY(lv_scale), FACTORY(lv_spangroup), FACTORY(lv_spinbox),
            FACTORY(lv_spinner), FACTORY(lv_table), FACTORY(lv_tabview), FACTORY(lv_tileview), FACTORY(lv_win)
        };
        #undef FACTORY
    }

    WidgetFactory factory = factories[kind].pointerValue;
    return factory != NULL ? factory : lv_obj_create;
}

static const char *retained_string(Layout *layout, NSString *value)
{
    NSData *bytes = [NSData dataWithBytes:value.UTF8String length:strlen(value.UTF8String) + 1];
    [layout->storage addObject:bytes];
    return bytes.bytes;
}

static const lv_image_dsc_t *image_for_source(Layout *layout, NSString *source, BOOL gif)
{
    NSString *key = [source stringByAppendingString:gif ? @"|gif" : @"|png"];
    NSValue *existing = layout->images[key];
    if (existing != nil) {
        return existing.pointerValue;
    }

    NSString *base64 = layout->assets[source];
    if (base64 == nil) {
        return NULL;
    }

    NSData *bytes = [[NSData alloc] initWithBase64EncodedString:base64 options:0];
    const uint8_t *data = bytes.bytes;
    if (bytes.length < (gif ? 10 : 24) || bytes.length > UINT32_MAX) {
        return NULL;
    }

    unsigned width;
    unsigned height;
    if (gif) {
        if (memcmp(data, "GIF87a", 6) != 0 && memcmp(data, "GIF89a", 6) != 0) {
            return NULL;
        }
        width = data[6] | (data[7] << 8);
        height = data[8] | (data[9] << 8);
    } else {
        const uint8_t pngSignature[] = {137, 80, 78, 71, 13, 10, 26, 10};
        if (memcmp(data, pngSignature, sizeof(pngSignature)) != 0
            || data[16] != 0 || data[17] != 0 || data[20] != 0 || data[21] != 0) {
            return NULL;
        }
        width = (data[18] << 8) | data[19];
        height = (data[22] << 8) | data[23];
    }
    if (width < 1 || height < 1 || width > 4096 || height > 4096) {
        return NULL;
    }

    NSMutableData *storage = [NSMutableData dataWithLength:sizeof(lv_image_dsc_t)];
    lv_image_dsc_t *image = storage.mutableBytes;
    image->header.magic = LV_IMAGE_HEADER_MAGIC;
    image->header.cf = LV_COLOR_FORMAT_RAW_ALPHA;
    image->header.w = width;
    image->header.h = height;
    image->data_size = (uint32_t)bytes.length;
    image->data = data;
    [layout->storage addObject:bytes];
    [layout->storage addObject:storage];
    layout->images[key] = [NSValue valueWithPointer:image];

    return image;
}

static const char *symbol_for_icon(NSString *key)
{
    if ([key isEqualToString:@"chevron_left"]) return LV_SYMBOL_LEFT;
    if ([key isEqualToString:@"chevron_right"]) return LV_SYMBOL_RIGHT;
    if ([key isEqualToString:@"checkmark"]) return LV_SYMBOL_OK;
    if ([key isEqualToString:@"close"]) return LV_SYMBOL_CLOSE;
    if ([key isEqualToString:@"plus"]) return LV_SYMBOL_PLUS;
    if ([key isEqualToString:@"home"]) return LV_SYMBOL_HOME;
    if ([key isEqualToString:@"settings"]) return LV_SYMBOL_SETTINGS;
    if ([key isEqualToString:@"wifi"]) return LV_SYMBOL_WIFI;
    return NULL;
}

static void button_label(lv_obj_t *object, NSDictionary *widget, NSDictionary *properties)
{
    lv_obj_t *label = lv_label_create(object);
    lv_label_set_text(label, string(widget, @"text").UTF8String);
    lv_obj_center(label);
    text_style(label, widget[@"textColor"], font_for_size(number(widget, @"font")), LV_PART_MAIN);

    NSString *alignment = string(properties, @"text_alignment");
    const char *left = symbol_for_icon(string(properties, @"leading_icon"));
    const char *right = symbol_for_icon(string(properties, @"trailing_icon"));
    if (![alignment isEqualToString:@"center"] || left != NULL || right != NULL) {
        lv_text_align_t align = [alignment isEqualToString:@"left"] ? LV_TEXT_ALIGN_LEFT
            : [alignment isEqualToString:@"right"] ? LV_TEXT_ALIGN_RIGHT : LV_TEXT_ALIGN_CENTER;
        lv_obj_set_width(label, lv_pct(100));
        lv_obj_set_style_text_align(label, align, LV_PART_MAIN);
    }

    int slot = number(widget, @"iconSlot");
    const char *icons[] = {left, right};
    for (int side = 0; side < 2; side++) {
        if (icons[side] == NULL) {
            continue;
        }
        lv_obj_t *icon = lv_label_create(object);
        lv_label_set_text(icon, icons[side]);
        text_style(icon, widget[@"textColor"], LV_FONT_DEFAULT, LV_PART_MAIN);
        if (side == 0) {
            lv_obj_set_style_pad_left(label, slot, LV_PART_MAIN);
            lv_obj_align(icon, LV_ALIGN_LEFT_MID, 0, 0);
        } else {
            lv_obj_set_style_pad_right(label, slot, LV_PART_MAIN);
            lv_obj_align(icon, LV_ALIGN_RIGHT_MID, 0, 0);
        }
    }
}

static void configure_chart(lv_obj_t *object, NSDictionary *widget, NSDictionary *properties, NSNumber *primary)
{
    NSString *type = string(properties, @"type");
    lv_chart_type_t mode = [type isEqualToString:@"bar"] ? LV_CHART_TYPE_BAR
        : [type isEqualToString:@"stacked"] ? LV_CHART_TYPE_STACKED
        : [type isEqualToString:@"scatter"] ? LV_CHART_TYPE_SCATTER : LV_CHART_TYPE_LINE;
    lv_chart_set_type(object, mode);

    NSArray<NSNumber *> *values = widget[@"chartValues"];
    if (values.count == 0) {
        return;
    }
    int32_t x[256];
    int32_t y[256];
    uint32_t count = (uint32_t)MIN(values.count, 256);
    int32_t low = 0;
    int32_t high = 100;
    for (uint32_t i = 0; i < count; i++) {
        int value = values[i].intValue;
        x[i] = (int32_t)i;
        y[i] = mode == LV_CHART_TYPE_STACKED ? MAX(value, 0) : value;
        low = MIN(low, y[i]);
        high = MAX(high, y[i]);
    }
    lv_chart_set_point_count(object, count);
    lv_chart_set_axis_range(object, LV_CHART_AXIS_PRIMARY_Y, low, high);
    NSNumber *seriesColor = primary ?: widget[@"color"];
    lv_chart_series_t *series = lv_chart_add_series(object, lv_color_hex(seriesColor.unsignedIntValue),
                                                   LV_CHART_AXIS_PRIMARY_Y);
    if (series != NULL) {
        if (mode == LV_CHART_TYPE_SCATTER) {
            lv_chart_set_axis_range(object, LV_CHART_AXIS_PRIMARY_X, 0, MAX(1, (int32_t)count - 1));
            lv_chart_set_series_values2(object, series, x, y, count);
        } else {
            lv_chart_set_series_values(object, series, y, count);
        }
    }
}

static void configure_table(lv_obj_t *object, NSDictionary *widget)
{
    lv_obj_set_style_border_width(object, 0, LV_PART_MAIN);
    lv_obj_set_style_pad_all(object, number(widget, @"padding"), LV_PART_MAIN);
    lv_obj_set_style_pad_all(object, 4, LV_PART_ITEMS);
    lv_obj_set_style_bg_opa(object, LV_OPA_TRANSP, LV_PART_ITEMS);
    background(object, widget[@"cellBackground"] ?: widget[@"background"], LV_PART_ITEMS);
    text_style(object, widget[@"cellTextColor"] ?: widget[@"textColor"], font_for_size(number(widget, @"font")), LV_PART_ITEMS);

    NSArray<NSArray<NSString *> *> *rows = widget[@"tableRows"];
    NSUInteger columns = 0;
    for (NSArray *row in rows) {
        columns = MAX(columns, row.count);
    }
    if (columns == 0) {
        return;
    }

    int width = MAX((int)columns, number(widget, @"contentWidth"));
    lv_table_set_row_count(object, (uint32_t)rows.count);
    lv_table_set_column_count(object, (uint32_t)columns);
    for (uint32_t column = 0; column < columns; column++) {
        lv_table_set_column_width(object, column, width / (int)columns + (column < width % (int)columns));
    }
    for (uint32_t row = 0; row < rows.count; row++) {
        for (uint32_t column = 0; column < rows[row].count; column++) {
            lv_table_set_cell_value(object, row, column, rows[row][column].UTF8String);
        }
    }
}

static void configure_widget(lv_obj_t *object, NSDictionary *widget, NSString *kind, Layout *layout)
{
    NSDictionary *props = widget[@"properties"];
    const char *text = string(widget, @"text").UTF8String;
    int low = number(widget, @"minimum");
    int high = number(widget, @"maximum");
    int value = number(widget, @"value");

    if ([kind isEqualToString:@"lv_label"]) {
        NSString *mode = string(widget, @"longMode");
        NSDictionary *modes = @{@"dots": @(LV_LABEL_LONG_MODE_DOTS), @"clip": @(LV_LABEL_LONG_MODE_CLIP),
                                @"scroll": @(LV_LABEL_LONG_MODE_SCROLL), @"scroll_circular": @(LV_LABEL_LONG_MODE_SCROLL_CIRCULAR)};
        lv_label_set_long_mode(object, modes[mode] == nil ? LV_LABEL_LONG_MODE_WRAP : [modes[mode] intValue]);
        lv_label_set_text(object, text);
    } else if ([kind isEqualToString:@"lv_button"]) {
        button_label(object, widget, props);
        if ([string(props, @"remove_border") boolValue]) lv_obj_set_style_border_width(object, 0, LV_PART_MAIN);
        if ([string(props, @"remove_shadow") boolValue]) lv_obj_set_style_shadow_opa(object, LV_OPA_TRANSP, LV_PART_MAIN);
    } else if ([kind isEqualToString:@"lv_checkbox"]) {
        lv_checkbox_set_text(object, text);
    } else if ([kind isEqualToString:@"lv_slider"]) {
        lv_slider_set_range(object, low, high);
        lv_slider_set_value(object, value, LV_ANIM_OFF);
    } else if ([kind isEqualToString:@"lv_bar"]) {
        lv_bar_set_range(object, low, high);
        lv_bar_set_value(object, value, LV_ANIM_OFF);
    } else if ([kind isEqualToString:@"lv_textarea"]) {
        lv_textarea_set_one_line(object, number(widget, @"oneLine"));
        lv_textarea_set_placeholder_text(object, string(widget, @"placeholder").UTF8String);
        lv_textarea_set_text(object, text);
        NSString *name = string(widget, @"name");
        if (name.length > 0 && layout->textAreas[name] == nil) {
            layout->textAreas[name] = [NSValue valueWithPointer:object];
        }
    } else if ([kind isEqualToString:@"lv_led"]) {
        lv_led_set_color(object, lv_color_hex(number(widget, @"color")));
        lv_led_set_brightness(object, number(widget, @"brightness"));
    } else if ([kind isEqualToString:@"lv_arc"]) {
        NSString *mode = string(props, @"mode");
        lv_arc_set_rotation(object, number(props, @"rotation"));
        lv_arc_set_mode(object, [mode isEqualToString:@"reverse"] ? LV_ARC_MODE_REVERSE
                        : [mode isEqualToString:@"symmetrical"] ? LV_ARC_MODE_SYMMETRICAL : LV_ARC_MODE_NORMAL);
        lv_arc_set_range(object, low, high);
        lv_arc_set_value(object, value);
    } else if ([kind isEqualToString:@"lv_buttonmatrix"]) {
        NSArray<NSString *> *values = widget[@"lines"];
        if (values.count > 0) {
            NSMutableData *storage = [NSMutableData dataWithLength:(values.count + 1) * sizeof(char *)];
            const char **map = storage.mutableBytes;
            for (NSUInteger index = 0; index < values.count; index++) {
                map[index] = retained_string(layout, values[index]);
            }
            [layout->storage addObject:storage];
            lv_buttonmatrix_set_map(object, map);
        }
        lv_buttonmatrix_set_one_checked(object, [string(props, @"one_checked") boolValue]);
    } else if ([kind isEqualToString:@"lv_calendar"]) {
        lv_calendar_set_month_shown(object, number(props, @"shown_year"), number(props, @"shown_month"));
    } else if ([kind isEqualToString:@"lv_chart"]) {
        configure_chart(object, widget, props, layout->primaryColor);
    } else if ([kind isEqualToString:@"lv_dropdown"] || [kind isEqualToString:@"lv_roller"]) {
        NSArray<NSString *> *options = widget[@"lines"];
        if (options.count > 0) {
            NSString *joined = [options componentsJoinedByString:@"\n"];
            if ([kind isEqualToString:@"lv_dropdown"]) {
                lv_dropdown_set_options(object, joined.UTF8String);
                lv_dropdown_set_selected(object, number(widget, @"selected"));
            } else {
                lv_roller_set_options(object, joined.UTF8String, LV_ROLLER_MODE_NORMAL);
                lv_roller_set_selected(object, number(widget, @"selected"), LV_ANIM_OFF);
            }
        }
    } else if ([kind isEqualToString:@"lv_image"] || [kind isEqualToString:@"lv_imagebutton"] || [kind isEqualToString:@"lv_gif"]) {
        BOOL gif = [kind isEqualToString:@"lv_gif"];
        const lv_image_dsc_t *image = image_for_source(layout, string(props, @"src"), gif);
        if (image != NULL) {
            if (gif) lv_gif_set_src(object, image);
            else if ([kind isEqualToString:@"lv_imagebutton"]) lv_imagebutton_set_src(object, LV_IMAGEBUTTON_STATE_RELEASED, NULL, image, NULL);
            else lv_image_set_src(object, image);
        }
    } else if ([kind isEqualToString:@"lv_keyboard"]) {
        NSDictionary *modes = @{@"text_upper": @(LV_KEYBOARD_MODE_TEXT_UPPER), @"text_arabic": @(LV_KEYBOARD_MODE_TEXT_ARABIC),
                                @"special": @(LV_KEYBOARD_MODE_SPECIAL), @"number": @(LV_KEYBOARD_MODE_NUMBER)};
        NSString *name = string(props, @"textarea");
        lv_keyboard_set_mode(object, [modes[string(props, @"mode")] intValue]);
        lv_keyboard_set_popovers(object, [string(props, @"popovers") boolValue]);
        if (name.length > 0) {
            [layout->keyboards addObject:@[[NSValue valueWithPointer:object], name]];
        }
    } else if ([kind isEqualToString:@"lv_line"]) {
        NSArray<NSArray<NSNumber *> *> *points = widget[@"points"];
        if (points.count > 0) {
            NSMutableData *storage = [NSMutableData dataWithLength:points.count * sizeof(lv_point_precise_t)];
            lv_point_precise_t *vertices = storage.mutableBytes;
            for (NSUInteger i = 0; i < points.count; i++) {
                vertices[i] = (lv_point_precise_t){points[i][0].intValue, points[i][1].intValue};
            }
            [layout->storage addObject:storage];
            lv_line_set_points(object, vertices, (uint32_t)points.count);
        }
        lv_line_set_y_invert(object, [string(props, @"y_invert") boolValue]);
    } else if ([kind isEqualToString:@"lv_scale"]) {
        lv_scale_set_range(object, low, high);
        lv_scale_set_total_tick_count(object, number(props, @"total_tick_count"));
        lv_scale_set_major_tick_every(object, number(props, @"major_tick_every"));
        lv_scale_set_label_show(object, [string(props, @"label_show") boolValue]);
    } else if ([kind isEqualToString:@"lv_spangroup"]) {
        lv_spangroup_set_overflow(object, [string(props, @"overflow") isEqualToString:@"ellipsis"]
                                  ? LV_SPAN_OVERFLOW_ELLIPSIS : LV_SPAN_OVERFLOW_CLIP);
        for (NSString *line in widget[@"lines"]) {
            lv_span_t *span = lv_spangroup_add_span(object);
            if (span != NULL) {
                lv_spangroup_set_span_text_static(object, span, retained_string(layout, line));
            }
        }
    } else if ([kind isEqualToString:@"lv_spinbox"]) {
        lv_spinbox_set_digit_count(object, number(props, @"digit_count"));
        lv_spinbox_set_rollover(object, [string(props, @"rollover") boolValue]);
        lv_spinbox_set_range(object, low, high);
        lv_spinbox_set_value(object, value);
    } else if ([kind isEqualToString:@"lv_spinner"]) {
        lv_spinner_set_anim_params(object, number(props, @"anim_duration"), number(props, @"arc_sweep"));
    } else if ([kind isEqualToString:@"lv_table"]) {
        configure_table(object, widget);
    } else if ([kind isEqualToString:@"lv_tabview"]) {
        for (NSString *tab in widget[@"lines"]) {
            lv_tabview_add_tab(object, tab.UTF8String);
        }
    } else if ([kind isEqualToString:@"lv_arclabel"]) {
        lv_arclabel_set_text(object, text);
        int radius = MIN(number(widget, @"contentWidth"), number(widget, @"contentHeight")) * 45 / 100;
        lv_arclabel_set_radius(object, MAX(radius, lv_obj_get_style_text_font(object, LV_PART_MAIN)->line_height + 1));
        lv_arclabel_set_dir(object, LV_ARCLABEL_DIR_CLOCKWISE);
        lv_arclabel_set_angle_start(object, 180);
        lv_arclabel_set_angle_size(object, 180);
        lv_arclabel_set_text_horizontal_align(object, LV_ARCLABEL_TEXT_ALIGN_CENTER);
        lv_arclabel_set_text_vertical_align(object, LV_ARCLABEL_TEXT_ALIGN_LEADING);
    } else if ([kind isEqualToString:@"lv_win"]) {
        lv_win_add_title(object, string(widget, @"title").UTF8String);
    } else if ([kind isEqualToString:@"lv_msgbox"]) {
        lv_msgbox_add_title(object, string(widget, @"title").UTF8String);
    }
}

static void position(lv_obj_t *object, NSDictionary *widget)
{
    lv_obj_set_size(object, number(widget, @"width"), number(widget, @"height"));
    lv_obj_set_pos(object, number(widget, @"x"), number(widget, @"y"));
}

static void create_widgets(NSArray<NSDictionary *> *widgets, lv_obj_t *parent, Layout *layout);

static void create_tiles(lv_obj_t *object, NSDictionary *widget, Layout *layout)
{
    int rows = number(widget, @"tileRows");
    int columns = number(widget, @"tileColumns");
    for (int row = 0; row < rows; row++) {
        for (int column = 0; column < columns; column++) {
            lv_dir_t dirs = (column > 0 ? LV_DIR_LEFT : 0) | (column + 1 < columns ? LV_DIR_RIGHT : 0)
                | (row > 0 ? LV_DIR_TOP : 0) | (row + 1 < rows ? LV_DIR_BOTTOM : 0);
            lv_obj_t *tile = lv_tileview_add_tile(object, column, row, dirs);
            for (NSDictionary *child in widget[@"children"]) {
                if (number(child, @"tile") == row * columns + column) {
                    create_widgets(@[child], tile, layout);
                }
            }
        }
    }
}

static void create_widgets(NSArray<NSDictionary *> *widgets, lv_obj_t *parent, Layout *layout)
{
    for (NSDictionary *widget in widgets) {
        NSString *kind = string(widget, @"kind");
        NSNumber *color = widget[@"textColor"];
        const lv_font_t *font = font_for_size(number(widget, @"font"));
        NSString *switchText = string(widget, @"switchLabel");
        lv_obj_t *container = parent;
        if (switchText.length > 0) {
            container = lv_obj_create(parent);
            lv_obj_remove_style_all(container);
            lv_obj_remove_flag(container, LV_OBJ_FLAG_CLICKABLE | LV_OBJ_FLAG_SCROLLABLE);
            lv_obj_set_style_pad_all(container, number(widget, @"padding"), LV_PART_MAIN);
            position(container, widget);
            if (number(widget, @"hidden")) lv_obj_add_flag(container, LV_OBJ_FLAG_HIDDEN);
        }

        lv_obj_t *object = factory_for_kind(kind)(container);
        BOOL isList = [kind isEqualToString:@"lv_list"];
        BOOL isTileView = [kind isEqualToString:@"lv_tileview"];
        if ([kind isEqualToString:@"lv_obj"] || isList) {
            lv_obj_set_style_pad_all(object, 0, 0);
            lv_obj_set_style_border_width(object, 0, 0);
            if (isList) {
                lv_obj_set_style_pad_row(object, number(widget, @"rowSpacing"), 0);
                lv_obj_set_scroll_dir(object, LV_DIR_VER);
            } else {
                lv_obj_remove_flag(object, LV_OBJ_FLAG_SCROLLABLE);
            }
        }
        if (container == parent && (widget[@"padding"] != nil || isTileView)) {
            lv_obj_set_style_pad_all(object, number(widget, @"padding"), LV_PART_MAIN);
        }
        if (widget[@"background"] == nil && (isList || [kind isEqualToString:@"lv_table"])) {
            lv_obj_set_style_bg_opa(object, LV_OPA_TRANSP, LV_PART_MAIN);
        }
        background(object, widget[@"background"], LV_PART_MAIN);
        text_style(object, color, font, LV_PART_MAIN);
        primary_style(object, kind, widget, layout->primaryColor);
        if (widget[@"radius"] != nil) lv_obj_set_style_radius(object, number(widget, @"radius"), LV_PART_MAIN);
        if (number(widget, @"checked")) lv_obj_add_state(object, LV_STATE_CHECKED);
        if (number(widget, @"hidden")) lv_obj_add_flag(object, LV_OBJ_FLAG_HIDDEN);
        if (number(widget, @"disabled")) lv_obj_add_state(object, LV_STATE_DISABLED);

        configure_widget(object, widget, kind, layout);
        if (container == parent) {
            position(object, widget);
        } else {
            lv_obj_set_pos(object, number(widget, @"switchTrackX"), 0);
            lv_obj_set_size(object, number(widget, @"switchTrackWidth"), number(widget, @"contentHeight"));
            lv_obj_t *label = lv_label_create(container);
            lv_label_set_long_mode(label, LV_LABEL_LONG_MODE_DOTS);
            lv_label_set_text(label, switchText.UTF8String);
            text_style(label, color, font, LV_PART_MAIN);
            int height = MIN(number(widget, @"contentHeight"), lv_obj_get_style_text_font(label, LV_PART_MAIN)->line_height);
            lv_obj_set_size(label, number(widget, @"switchLabelWidth"), height);
            lv_obj_align(label, LV_ALIGN_LEFT_MID, number(widget, @"switchLabelX"), 0);
        }

        if (isTileView) {
            create_tiles(object, widget, layout);
        } else {
            create_widgets(widget[@"children"], object, layout);
        }
    }
}

static void flush(lv_display_t *display, const lv_area_t *area, uint8_t *pixels)
{
    (void)area;
    (void)pixels;
    lv_display_flush_ready(display);
}

static BOOL write_frame(const uint8_t *pixels, uint32_t stride, int width, int height, NSString *depth)
{
    BOOL rgb565 = [depth isEqualToString:@"RGB565"];
    BOOL grayscale = [depth isEqualToString:@"L8"];
    BOOL mono = [depth isEqualToString:@"I1"];
    uint8_t row[4096 * 4];
    for (int y = 0; y < height; y++) {
        const uint8_t *source = pixels + (size_t)y * stride;
        if (rgb565 || grayscale || mono) {
            for (int x = 0; x < width; x++) {
                uint8_t *out = &row[x * 4];
                if (rgb565) {
                    uint16_t pixel;
                    memcpy(&pixel, source + x * 2, sizeof(pixel));
                    out[0] = (pixel & 31) * 255 / 31;
                    out[1] = ((pixel >> 5) & 63) * 255 / 63;
                    out[2] = (pixel >> 11) * 255 / 31;
                } else {
                    const uint8_t *in = source + x * 4;
                    int value = (299 * in[2] + 587 * in[1] + 114 * in[0]) / 1000;
                    out[0] = out[1] = out[2] = mono ? (value >= 128 ? 255 : 0) : value;
                }
                out[3] = 0xff;
            }
            source = row;
        }
        if (fwrite(source, 4, width, stdout) != (size_t)width) {
            return NO;
        }
    }
    return fflush(stdout) == 0;
}

int main(void)
{
    @autoreleasepool {
        NSData *input = [NSFileHandle.fileHandleWithStandardInput readDataToEndOfFile];
        NSDictionary *request = [NSJSONSerialization JSONObjectWithData:input options:0 error:NULL];
        if (![request isKindOfClass:NSDictionary.class]) {
            fputs("Expected an LVGL preview request.\n", stderr);
            return EXIT_FAILURE;
        }

        int width = number(request, @"width");
        int height = number(request, @"height");
        if (width < 1 || width > 4096 || height < 1 || height > 4096) {
            fputs("Invalid LVGL display size.\n", stderr);
            return EXIT_FAILURE;
        }

        NSMutableArray<NSData *> *storage = [NSMutableArray array];
        NSMutableDictionary<NSString *, NSValue *> *textAreas = [NSMutableDictionary dictionary];
        NSMutableArray<NSArray *> *keyboards = [NSMutableArray array];
        NSMutableDictionary<NSString *, NSValue *> *images = [NSMutableDictionary dictionary];
        Layout layout = {storage, textAreas, keyboards, request[@"assets"], images, request[@"primaryColor"]};

        lv_init();
        NSString *depth = string(request, @"depth");
        lv_color_format_t format = [depth isEqualToString:@"RGB565"] ? LV_COLOR_FORMAT_RGB565 : LV_COLOR_FORMAT_XRGB8888;
        uint32_t stride = lv_draw_buf_width_to_stride(width, format);
        uint32_t size = stride * height;
        void *pixels = calloc(1, size);
        lv_display_t *display = lv_display_create(width, height);
        if (pixels == NULL || display == NULL) {
            free(pixels);
            return EXIT_FAILURE;
        }

        lv_display_set_color_format(display, format);
        lv_display_set_buffers_with_stride(display, pixels, NULL, size, stride, LV_DISPLAY_RENDER_MODE_FULL);
        lv_display_set_flush_cb(display, flush);

        lv_obj_t *screen = lv_obj_create(NULL);
        lv_obj_set_style_pad_all(screen, 0, LV_PART_MAIN);
        background(screen, request[@"background"], LV_PART_MAIN);
        lv_obj_remove_flag(screen, LV_OBJ_FLAG_SCROLLABLE);
        create_widgets(request[@"widgets"], screen, &layout);
        for (NSArray *link in keyboards) {
            lv_obj_t *target = textAreas[link[1]].pointerValue;
            if (target != NULL) {
                lv_keyboard_set_textarea([link[0] pointerValue], target);
            }
        }

        lv_screen_load(screen);
        lv_refr_now(display);
        BOOL success = write_frame(pixels, stride, width, height, depth);
        lv_deinit();
        free(pixels);

        return success ? EXIT_SUCCESS : EXIT_FAILURE;
    }
}
