import SwiftUI

struct WidgetPropertyField: View {
    let property: WidgetProperty
    let value: Binding<String>

    var body: some View {
        switch property.control {
        case .text:
            TextField(property.title, text: value)
        case .multiline:
            LabeledContent(property.title) {
                TextEditor(text: value)
                    .font(.body)
                    .frame(minHeight: 52)
                    .accessibilityLabel(property.title)
            }
        case .number(let range):
            NumberField(property.title, value: Binding {
                Int(value.wrappedValue) ?? range.lowerBound
            } set: {
                value.wrappedValue = String($0)
            }, range: range)
        case .toggle:
            Toggle(property.title, isOn: Binding {
                value.wrappedValue == "true"
            } set: {
                value.wrappedValue = String($0)
            })
        case .choice(let options):
            Picker(property.title, selection: value) {
                ForEach(options, id: \.self) { option in
                    Text(option.replacingOccurrences(of: "_", with: " ").capitalized).tag(option)
                }
            }
        }
    }
}
