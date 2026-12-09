import SwiftUI

struct LivePreviewPage: View {
    @ObservedObject var workspace: Workspace
    var zoom: Double? = nil
    @State private var frame: CGImage?
    @State private var renderedScreen: UUID?
    @State private var renderedProject: UUID?
    @State private var errorMessage: String?

    private struct Selection: Equatable {
        let project: DesignProject?
        let screen: DesignScreen?
    }

    var body: some View {
        let selection = Selection(project: workspace.project, screen: workspace.screen)

        Group {
            if let project = selection.project, let screen = selection.screen {
                if let errorMessage {
                    ContentUnavailableView("Preview Unavailable", systemImage: "exclamationmark.triangle",
                                           description: Text(errorMessage))
                } else if let frame, renderedProject == project.id, renderedScreen == screen.id {
                    preview(frame, display: project.display, screenName: screen.name)
                } else {
                    ProgressView("Rendering LVGL Preview…")
                }
            } else {
                ContentUnavailableView("No Screen Open", systemImage: "display",
                                       description: Text("Select a screen in the layout editor."))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .underPageBackgroundColor))
        .navigationSubtitle(selection.screen?.name ?? "")
        .task(id: selection) {
            await render(selection)
        }
    }

    @ViewBuilder
    private func preview(_ frame: CGImage, display: DisplaySettings, screenName: String) -> some View {
        let image = Image(frame, scale: 1, label: Text("\(screenName) LVGL preview, \(display.dimensions)"))
            .resizable()
            .interpolation(.none)
        let shape = display.shape == .circular ? AnyShape(Circle()) : AnyShape(Rectangle())

        if let zoom {
            GeometryReader { viewport in
                ScrollView([.horizontal, .vertical]) {
                    image
                        .frame(width: Double(frame.width) * zoom, height: Double(frame.height) * zoom)
                        .clipShape(shape)
                        .padding(28)
                        .frame(minWidth: viewport.size.width, minHeight: viewport.size.height)
                }
                .defaultScrollAnchor(.center, for: .initialOffset)
                .defaultScrollAnchor(.center, for: .sizeChanges)
            }
        } else {
            image
                .scaledToFit()
                .clipShape(shape)
                .padding(16)
        }
    }

    private func render(_ selection: Selection) async {
        errorMessage = nil
        guard let project = selection.project, let screen = selection.screen else {
            frame = nil
            return
        }

        let width = project.display.width
        let height = project.display.height

        do {
            try await Task.sleep(for: .milliseconds(140))
            let request = try LVGLPreview.request(screen: screen, project: project, workspace: workspace)
            let data = try await LVGLPreviewRenderer.shared.frame(for: request, width: width, height: height)
            try Task.checkCancellation()

            let format: CGBitmapInfo = [.byteOrder32Little, CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue)]
            guard let provider = CGDataProvider(data: data as CFData),
                  let image = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                                      bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: format,
                                      provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent) else {
                throw LVGLPreviewError("The LVGL frame could not be displayed.")
            }

            frame = image
            renderedProject = project.id
            renderedScreen = screen.id
        } catch {
            if !Task.isCancelled {
                errorMessage = error.localizedDescription
            }
        }
    }
}
