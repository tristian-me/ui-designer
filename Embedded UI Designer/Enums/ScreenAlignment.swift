import Foundation

extension Workspace {
    enum ScreenAlignment {
        case start, center, end

        func offset(in freeSpace: Int) -> Int {
            switch self {
            case .start: 0
            case .center: freeSpace / 2
            case .end: freeSpace
            }
        }
    }
}
