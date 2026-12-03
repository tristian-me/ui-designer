import Foundation

enum LabelLongMode: String, Codable, CaseIterable, Identifiable {
    case wrap, dots, clip, scroll, scrollCircular = "scroll_circular"

    var id: Self { self }
    var title: String { rawValue.replacingOccurrences(of: "_", with: " ").capitalized }
}
