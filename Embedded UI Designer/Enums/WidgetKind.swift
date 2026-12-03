import Foundation

enum WidgetKind: String, Codable, CaseIterable, Identifiable {
    case container = "lv_obj"
    case label = "lv_label"
    case button = "lv_button"
    case checkbox = "lv_checkbox"
    case toggle = "lv_switch"
    case slider = "lv_slider"
    case bar = "lv_bar"
    case textArea = "lv_textarea"
    case led = "lv_led"
    case texture3D = "lv_3dtexture"
    case animationImage = "lv_animimg"
    case arc = "lv_arc"
    case arcLabel = "lv_arclabel"
    case buttonMatrix = "lv_buttonmatrix"
    case calendar = "lv_calendar"
    case canvas = "lv_canvas"
    case chart = "lv_chart"
    case dropdown = "lv_dropdown"
    case gif = "lv_gif"
    case image = "lv_image"
    case imageButton = "lv_imagebutton"
    case pinyinIME = "lv_ime_pinyin"
    case keyboard = "lv_keyboard"
    case line = "lv_line"
    case list = "lv_list"
    case lottie = "lv_lottie"
    case menu = "lv_menu"
    case messageBox = "lv_msgbox"
    case roller = "lv_roller"
    case scale = "lv_scale"
    case spanGroup = "lv_spangroup"
    case spinbox = "lv_spinbox"
    case spinner = "lv_spinner"
    case table = "lv_table"
    case tabView = "lv_tabview"
    case tileView = "lv_tileview"
    case window = "lv_win"

    var canContainWidgets: Bool { self == .container || acceptsChildWidgetSheet }
    var acceptsChildWidgetSheet: Bool { self == .tileView || self == .list }

    var id: Self { self }

    var title: String {
        switch self {
        case .container: "Container"
        case .label: "Label"
        case .button: "Button"
        case .checkbox: "Checkbox"
        case .toggle: "Switch"
        case .slider: "Slider"
        case .bar: "Bar"
        case .textArea: "Text Area"
        case .led: "LED"
        case .texture3D: "3D Texture"
        case .animationImage: "Animation Image"
        case .arc: "Arc"
        case .arcLabel: "Arc Label"
        case .buttonMatrix: "Button Matrix"
        case .calendar: "Calendar"
        case .canvas: "Canvas"
        case .chart: "Chart"
        case .dropdown: "Drop-Down List"
        case .gif: "GIF"
        case .image: "Image"
        case .imageButton: "Image Button"
        case .pinyinIME: "Pinyin IME"
        case .keyboard: "Keyboard"
        case .line: "Line"
        case .list: "List"
        case .lottie: "Lottie"
        case .menu: "Menu"
        case .messageBox: "Message Box"
        case .roller: "Roller"
        case .scale: "Scale"
        case .spanGroup: "Spangroup"
        case .spinbox: "Spinbox"
        case .spinner: "Spinner"
        case .table: "Table"
        case .tabView: "Tab View"
        case .tileView: "Tile View"
        case .window: "Window"
        }
    }

    var icon: String {
        switch self {
        case .container: "rectangle.dashed"
        case .label: "textformat"
        case .button: "button.programmable"
        case .checkbox: "checkmark.square"
        case .toggle: "switch.2"
        case .slider: "slider.horizontal.3"
        case .bar: "chart.bar.xaxis"
        case .textArea: "rectangle.and.pencil.and.ellipsis"
        case .led: "lightbulb"
        case .texture3D: "cube"
        case .animationImage: "photo.stack"
        case .arc: "gauge.with.dots.needle.50percent"
        case .arcLabel: "textformat"
        case .buttonMatrix: "square.grid.3x2"
        case .calendar: "calendar"
        case .canvas: "paintbrush"
        case .chart: "chart.xyaxis.line"
        case .dropdown: "chevron.down.square"
        case .gif: "film"
        case .image: "photo"
        case .imageButton: "photo.on.rectangle"
        case .pinyinIME: "character.bubble"
        case .keyboard: "keyboard"
        case .line: "line.diagonal"
        case .list: "list.bullet"
        case .lottie: "play.rectangle"
        case .menu: "line.3.horizontal"
        case .messageBox: "text.bubble"
        case .roller: "arrow.up.and.down"
        case .scale: "ruler"
        case .spanGroup: "text.alignleft"
        case .spinbox: "number.square"
        case .spinner: "circle.dotted"
        case .table: "tablecells"
        case .tabView: "rectangle.topthird.inset.filled"
        case .tileView: "square.grid.2x2"
        case .window: "macwindow"
        }
    }

    var hasText: Bool {
        [.label, .arcLabel, .button, .checkbox, .textArea].contains(self)
    }

    var hasRange: Bool { [.slider, .bar, .arc, .scale, .spinbox].contains(self) }
    var hasValue: Bool { hasRange && self != .scale }

    var requiresFirmware: Bool {
        [.texture3D, .pinyinIME, .lottie].contains(self)
    }

    var canCheck: Bool { self == .toggle || self == .checkbox }

    var size: (width: Int, height: Int) {
        switch self {
        case .container: (160, 100)
        case .label, .checkbox: (112, 24)
        case .button: (96, 38)
        case .toggle: (46, 24)
        case .slider, .bar: (112, 16)
        case .textArea: (140, 54)
        case .led: (24, 24)
        case .texture3D: (120, 90)
        case .animationImage: (120, 90)
        case .arc: (82, 82)
        case .arcLabel: (126, 72)
        case .buttonMatrix: (144, 76)
        case .calendar: (154, 128)
        case .canvas: (128, 84)
        case .chart: (148, 88)
        case .dropdown: (134, 34)
        case .gif: (120, 90)
        case .image: (120, 90)
        case .imageButton: (104, 40)
        case .pinyinIME: (150, 42)
        case .keyboard: (188, 88)
        case .line: (112, 48)
        case .list: (132, 99)
        case .lottie: (120, 90)
        case .menu: (140, 100)
        case .messageBox: (156, 92)
        case .roller: (110, 68)
        case .scale: (140, 32)
        case .spanGroup: (148, 48)
        case .spinbox: (104, 34)
        case .spinner: (56, 56)
        case .table: (146, 91)
        case .tabView: (172, 106)
        case .tileView: (166, 106)
        case .window: (156, 106)
        }
    }
}
