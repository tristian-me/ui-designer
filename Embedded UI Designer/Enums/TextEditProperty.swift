import Foundation

extension ProjectEditHistory.TextField {
    enum Property: Equatable {
        case keyPath(AnyKeyPath)
        case named(String)
    }
}
