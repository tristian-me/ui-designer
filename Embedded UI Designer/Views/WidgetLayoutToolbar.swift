import SwiftUI

struct WidgetLayoutToolbar: ToolbarContent {
    @ObservedObject var workspace: Workspace
    let showsLayerOrder: Bool

    var body: some ToolbarContent {
        if showsLayerOrder {
            group("Layer Order") {
                layerButton("Bring Forward", icon: "arrow.up", move: .forward)
                layerButton("Send Backward", icon: "arrow.down", move: .backward)
                layerButton("Send to Back", icon: "arrow.down.to.line", move: .back)
                layerButton("Bring to Front", icon: "arrow.up.to.line", move: .front)
            }
        }
        group("Screen Alignment") {
            alignmentButton("Center on Screen", icon: "scope", axes: [.horizontal, .vertical])
            alignmentButton("Center Vertically", icon: "arrow.up.and.down", axes: .vertical)
            alignmentButton("Center Horizontally", icon: "arrow.left.and.right", axes: .horizontal)
            alignmentMenu
        }
    }

    private var alignmentMenu: some View {
        Menu {
            Section("Align") {
                positionButton("Top", vertical: .start)
                positionButton("Right", horizontal: .end)
                positionButton("Bottom", vertical: .end)
                positionButton("Left", horizontal: .start)
            }
            Section("Align to Corners") {
                positionButton("Top Left", horizontal: .start, vertical: .start)
                positionButton("Top Right", horizontal: .end, vertical: .start)
                positionButton("Bottom Left", horizontal: .start, vertical: .end)
                positionButton("Bottom Right", horizontal: .end, vertical: .end)
            }
        } label: {
            Label("Align to Screen", systemImage: "rectangle.on.rectangle.angled")
                .labelStyle(.iconOnly)
                .frame(width: 34, height: 36)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .help("Align the widget to a screen edge or corner")
        .disabled(!workspace.canAlignSelection)
    }

    private func positionButton(_ title: LocalizedStringKey, horizontal: Workspace.ScreenAlignment? = nil,
                                vertical: Workspace.ScreenAlignment? = nil) -> some View {
        Button(title) { workspace.alignSelectedWidget(horizontal: horizontal, vertical: vertical) }
    }

    private func group<Content: View>(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) -> some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            HStack(spacing: 0, content: content)
            .padding(.horizontal, 4)
            .glassEffect(.regular, in: .capsule)
            .padding(.trailing, 10)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text(title))
        }
        .sharedBackgroundVisibility(.hidden)
    }

    private func alignmentButton(_ title: LocalizedStringKey, icon: String, axes: Axis.Set) -> some View {
        control(title, icon: icon) { workspace.centerSelectedWidget(along: axes) }
            .disabled(!workspace.canAlignSelection)
    }

    private func layerButton(_ title: LocalizedStringKey, icon: String, move: Workspace.LayerMove) -> some View {
        control(title, icon: icon) { workspace.moveSelectedWidget(move) }
            .disabled(!workspace.canMoveSelectedWidget(move))
    }

    private func control(_ title: LocalizedStringKey, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .labelStyle(.iconOnly)
                .frame(width: 34, height: 36)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(Text(title))
    }
}
