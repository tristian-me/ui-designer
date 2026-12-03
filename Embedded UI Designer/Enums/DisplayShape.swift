import Foundation

enum DisplayShape: String, Codable, CaseIterable, Identifiable {
    case rectangular = "Rectangular"
    case circular = "Circular"

    var id: Self { self }
}
