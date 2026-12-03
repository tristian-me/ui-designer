import SwiftUI

struct AddChildWidgetPage: View {
    let parent: Widget
    let add: (Widget) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var draft: Widget
    @State private var row = 0
    @State private var column = 0

    init(parent: Widget, add: @escaping (Widget) -> Void) {
        self.parent = parent
        self.add = add
        _draft = State(initialValue: Widget(kind: .label, availableWidth: parent.contentWidth,
                                           availableHeight: parent.contentHeight))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Add Widget to \(parent.kind.title)")
                .font(.title2.bold())
                .padding(.horizontal, 20)

            Form {
                Section {
                    Picker("Widget Type", selection: kind) {
                        ForEach(WidgetKind.allCases.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }) { kind in
                            Label(kind.title, systemImage: kind.icon).tag(kind)
                        }
                    }
                    if parent.kind == .tileView {
                        Picker("Row", selection: $row) {
                            ForEach(0..<parent.tileRows, id: \.self) { index in
                                Text("\(index + 1)").tag(index)
                            }
                        }
                        Picker("Column", selection: $column) {
                            ForEach(0..<parent.tileColumns, id: \.self) { index in
                                Text("\(index + 1)").tag(index)
                            }
                        }
                    }
                }

                WidgetFields(widget: draft, source: .draft($draft), positionsAutomatically: parent.kind == .list)
                    .id(draft.kind)
            }
            .formStyle(.grouped)

            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Add Widget", action: addWidget)
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 20)
        }
        .padding(.vertical, 20)
        .frame(width: 440, height: 510)
    }

    private var kind: Binding<WidgetKind> {
        Binding { draft.kind } set: { kind in
            draft = Widget(kind: kind, availableWidth: parent.contentWidth, availableHeight: parent.contentHeight)
        }
    }

    private func addWidget() {
        var widget = draft
        if parent.kind == .tileView {
            widget.tileRow = row
            widget.tileColumn = column
        }
        dismiss()
        add(widget)
    }
}
