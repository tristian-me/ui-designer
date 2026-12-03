import SwiftUI

struct CanvasToolbar: ToolbarContent {
    @Binding var options: CanvasOptions

    var body: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            HStack(spacing: 0) {
                control("Show Grid", icon: "grid", isOn: $options.showsGrid,
                        help: "Show the 8-pixel grid")
                control("Lock to Grid", icon: "lock", isOn: $options.locksToGrid,
                        help: "Snap dragged widgets to the 8-pixel grid")
                control("Snap Alignment", icon: "align.horizontal.center", isOn: $options.snapsAlignment,
                        help: "Snap dragged widgets to nearby edges and centers")
                control("Show Alignment Guides", icon: "plus.viewfinder", isOn: $options.showsAlignmentGuides,
                        help: "Show pink alignment guides while dragging")
            }
            .padding(.horizontal, 4)
            .glassEffect(.regular, in: .capsule)
            .padding(.trailing, 10)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Canvas Tools")
        }
        .sharedBackgroundVisibility(.hidden)
    }

    private func control(_ title: LocalizedStringKey, icon: String, isOn: Binding<Bool>,
                         help: LocalizedStringKey) -> some View {
        Button {
            isOn.wrappedValue.toggle()
        } label: {
            Label {
                Text(title)
            } icon: {
                Image(systemName: icon)
                    .foregroundStyle(isOn.wrappedValue ? Color.accentColor : Color.primary)
            }
            .frame(width: 34, height: 36)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .labelStyle(.iconOnly)
        .help(Text(help))
        .accessibilityAddTraits(isOn.wrappedValue ? .isSelected : [])
    }
}
