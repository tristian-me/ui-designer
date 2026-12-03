import SwiftUI

struct WidgetFields: View {
    enum Source {
        case workspace(Workspace)
        case draft(Binding<Widget>)
    }

    let widget: Widget
    let source: Source
    var expand: ((Axis.Set) -> Void)?
    var expandsToParent = false
    var positionsAutomatically = false
    var appearanceOnly = false

    var body: some View {
        if appearanceOnly {
            paddingFields
            appearanceFields
        } else {
            inspectorFields
        }
    }

    @ViewBuilder
    private var inspectorFields: some View {
        Section {
            Label(widget.kind.title, systemImage: widget.kind.icon).font(.headline)
            TextField("Widget ID", text: binding(\.name))
                .help("Exported as the LVGL object name")
        }
        if case .workspace(let workspace) = source {
            let styles = (workspace.project?.widgetStyles ?? []).filter { $0.kind == widget.kind }

            Section {
                Menu {
                    ForEach(styles) { style in
                        Button(style.name) { workspace.applyWidgetStyle(style, to: widget.id) }
                    }
                } label: {
                    Text("Apply Style")
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .frame(maxWidth: .infinity)
                .disabled(styles.isEmpty)
                .help(styles.isEmpty ? "Save a style for this widget type first." : "Apply a saved style to this widget")
            }
        }

        if widget.kind.requiresFirmware {
            Section("LVGL Export") {
                Label("Exports as a layout placeholder. Implement the widget in firmware.", systemImage: "info.circle")
                    .font(.caption)
            }
        }

        Section("Geometry") {
            if !positionsAutomatically {
                NumberField("X", value: binding(\.x), range: -4096...4096)
                NumberField("Y", value: binding(\.y), range: -4096...4096)
            }
            NumberField("Width", value: binding(\.width), range: 1...4096)
            NumberField("Height", value: binding(\.height), range: 1...4096)
            if let expand {
                expandControls(expand)
            }
        }
        paddingFields
        if widget.kind.hasText || widget.kind.canCheck || widget.kind.hasRange || widget.kind == .led {
            Section("Content") { contentFields }
        }

        if !widget.kind.properties.isEmpty {
            Section("Widget Properties") {
                ForEach(widget.kind.properties) { property in
                    WidgetPropertyField(property: property, value: propertyBinding(property))
                }
                if widget.kind == .table {
                    tableAppearance
                }
                if widget.kind == .image, case .workspace(let workspace) = source {
                    Button("Add Image…") { workspace.chooseImage(for: widget.id) }
                } else if widget.kind.needsImageSource {
                    Text("Use a registered LVGL image name or a source path recognized by your target.")
                        .font(.caption)
                }
            }
        }

        appearanceFields
        Section("Object State") {
            Toggle("Hidden", isOn: binding(\.hidden))
            Toggle("Disabled", isOn: binding(\.disabled))
        }
    }

    private var paddingFields: some View {
        Section("Padding") {
            Toggle("Custom Padding", isOn: paddingEnabled)
                .help("Turn this off to use LVGL theme padding. Set All Sides to 0 to remove padding.")
            if widget.padding != nil {
                NumberField("All Sides", value: paddingValue, range: 0...4096)
                    .help("Inset on every side in pixels. Limited by the widget’s size.")
            }
        }
    }

    private var appearanceFields: some View {
        let showsSwitchText = !widget.switchLabel.isEmpty || (appearanceOnly && widget.kind == .toggle)

        return Section("Appearance") {
            if [.label, .arcLabel, .button, .table].contains(widget.kind) || showsSwitchText {
                ProjectFontPicker(title: "Font", inheritedTitle: "Project Default",
                                  font: binding(\.font))
            }

            if widget.kind != .led {
                ColorOverride("Background Color", value: binding(\.background))
            }

            if widget.kind.hasText || showsSwitchText {
                ColorOverride("Text Color", value: binding(\.textColor))
            }

            if appearanceOnly && widget.kind == .led {
                ledAppearance
            }

            if appearanceOnly && widget.kind == .table {
                tableAppearance
            }

            Toggle("Custom Corner Radius", isOn: radiusEnabled())

            if widget.radius != nil {
                NumberField("Radius", value: radiusValue(), range: 0...4096)
            }
        }
    }

    @ViewBuilder
    private var ledAppearance: some View {
        ColorPicker("LED Color", selection: ColorBinding(binding(\.color)).color,
                    supportsOpacity: false)
        NumberField("Brightness", value: binding(\.brightness), range: 0...255)
    }

    @ViewBuilder
    private var tableAppearance: some View {
        ColorOverride("Cell Background Color", value: binding(\.cellBackground),
                      defaultColor: widget.background ?? 0xffffff)
        ColorOverride("Cell Text Color", value: binding(\.cellTextColor), defaultColor: 0)
    }

    private func binding<Value>(_ keyPath: WritableKeyPath<Widget, Value>) -> Binding<Value> {
        switch source {
        case .workspace(let workspace):
            return workspace.widgetBinding(widget, keyPath)
        case .draft(let draft):
            return draft[dynamicMember: keyPath]
        }
    }

    private func propertyBinding(_ property: WidgetProperty) -> Binding<String> {
        switch source {
        case .workspace(let workspace):
            return Binding {
                property.value(in: workspace.selectedWidget ?? widget)
            } set: { value in
                let isText = switch property.control {
                case .text, .multiline: true
                default: false
                }

                workspace.setWidgetProperty(value, for: property.key, on: widget.id, isText: isText)
            }
        case .draft(let draft):
            return Binding {
                property.value(in: draft.wrappedValue)
            } set: { value in
                draft.wrappedValue.setProperty(value, for: property.key)
            }
        }
    }

    private func expandControls(_ action: @escaping (Axis.Set) -> Void) -> some View {
        let width: LocalizedStringKey = expandsToParent ? "Expand to Parent Width" : "Expand to Screen Width"
        let height: LocalizedStringKey = expandsToParent ? "Expand to Parent Height" : "Expand to Screen Height"
        let full: LocalizedStringKey = expandsToParent ? "Expand to Full Parent Size" : "Expand to Full Screen"
        let group: LocalizedStringKey = expandsToParent ? "Expand to Parent" : "Expand to Screen"

        return HStack(spacing: 4) {
            expandButton(width, icon: "arrow.left.and.right", axes: .horizontal, action: action)
            expandButton(height, icon: "arrow.up.and.down", axes: .vertical, action: action)
            expandButton(full, icon: "arrow.up.left.and.arrow.down.right",
                         axes: [.horizontal, .vertical], action: action)
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(group))
    }

    private func expandButton(_ title: LocalizedStringKey, icon: String, axes: Axis.Set, action: @escaping (Axis.Set) -> Void) -> some View {
        Button {
            action(axes)
        } label: {
            Label(title, systemImage: icon)
                .labelStyle(.iconOnly)
                .frame(maxWidth: .infinity)
                .frame(height: 14)
        }
        .help(Text(title))
    }

    @ViewBuilder
    private var contentFields: some View {
        if widget.kind.hasText {
            TextField("Text", text: binding(\.text), axis: .vertical)
                .lineLimit(1...4)
        }

        if widget.kind == .label {
            Picker("Long Text", selection: binding(\.longMode)) {
                ForEach(LabelLongMode.allCases) { Text($0.title).tag($0) }
            }
        }

        if widget.kind == .textArea {
            TextField("Placeholder", text: binding(\.placeholder))
            Toggle("Single Line", isOn: binding(\.oneLine))
        }

        if widget.kind.canCheck {
            Toggle("Checked", isOn: binding(\.checked))
        }

        if widget.kind.hasRange {
            NumberField("Minimum", value: binding(\.minimum), range: -32768...32767)
            NumberField("Maximum", value: binding(\.maximum), range: -32768...32767)

            if widget.kind.hasValue {
                NumberField("Value", value: binding(\.value), range: widget.range)
            }
        }

        if widget.kind == .led {
            ledAppearance
        }
    }

    private var paddingEnabled: Binding<Bool> {
        let padding = binding(\.padding)

        return Binding { padding.wrappedValue != nil } set: { padding.wrappedValue = $0 ? 8 : nil }
    }

    private var paddingValue: Binding<Int> {
        let padding = binding(\.padding)

        return Binding { padding.wrappedValue ?? 0 } set: { padding.wrappedValue = $0 }
    }

    private func radiusEnabled() -> Binding<Bool> {
        let binding = binding(\.radius)

        return Binding { binding.wrappedValue != nil } set: { binding.wrappedValue = $0 ? 6 : nil }
    }

    private func radiusValue() -> Binding<Int> {
        let binding = binding(\.radius)

        return Binding { binding.wrappedValue ?? 0 } set: { binding.wrappedValue = $0 }
    }
}
