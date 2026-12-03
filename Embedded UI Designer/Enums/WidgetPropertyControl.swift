import Foundation

extension WidgetProperty {
    enum Control {
        case text
        case multiline
        case number(ClosedRange<Int>)
        case toggle
        case choice([String])
    }
}
