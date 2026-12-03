import Foundation

extension ProjectStyle {
    enum Font: Int, Codable, CaseIterable, Identifiable {
        case montserrat12 = 12
        case montserrat14 = 14
        case montserrat16 = 16
        case montserrat20 = 20
        case montserrat24 = 24
        case montserrat28 = 28
        case montserrat32 = 32

        var id: Self { self }
    }
}
