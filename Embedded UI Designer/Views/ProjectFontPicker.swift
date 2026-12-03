import SwiftUI

struct ProjectFontPicker: View {
    let title: String
    let inheritedTitle: String
    @Binding var font: ProjectStyle.Font?

    var body: some View {
        Picker(title, selection: selection) {
            Text(inheritedTitle).tag(0)
            ForEach(ProjectStyle.Font.allCases) { font in
                Text("Montserrat \(font.rawValue) px").tag(font.rawValue)
            }
        }
    }

    private var selection: Binding<Int> {
        Binding { font?.rawValue ?? 0 } set: { font = ProjectStyle.Font(rawValue: $0) }
    }
}
