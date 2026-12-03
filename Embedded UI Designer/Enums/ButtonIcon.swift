enum ButtonIcon: String, CaseIterable {
    case none
    case chevronLeft = "chevron_left"
    case chevronRight = "chevron_right"
    case checkmark
    case close
    case plus
    case home
    case settings
    case wifi

    var systemImage: String {
        switch self {
        case .none: ""
        case .chevronLeft: "chevron.left"
        case .chevronRight: "chevron.right"
        case .checkmark: "checkmark"
        case .close: "xmark"
        case .plus: "plus"
        case .home: "house"
        case .settings: "gearshape"
        case .wifi: "wifi"
        }
    }

    var lvglSymbol: String {
        switch self {
        case .none: ""
        case .chevronLeft: "LV_SYMBOL_LEFT"
        case .chevronRight: "LV_SYMBOL_RIGHT"
        case .checkmark: "LV_SYMBOL_OK"
        default: "LV_SYMBOL_" + rawValue.uppercased()
        }
    }
}
