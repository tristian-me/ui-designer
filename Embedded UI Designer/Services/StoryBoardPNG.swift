import AppKit
import SwiftUI

enum StoryBoardPNG {
    static func write(_ content: some View, size: CGSize, to url: URL) throws {
        guard size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0 else {
            throw EncodingError.renderFailed
        }

        let renderer = ImageRenderer(content: content)
        renderer.proposedSize = ProposedViewSize(size)
        renderer.isOpaque = true
        // Keep large boards intact and bound the size of the bitmap allocation.
        renderer.scale = min(2, 8192 / max(size.width, size.height),
                             sqrt(32_000_000 / size.width / size.height))

        guard let image = renderer.cgImage,
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
            throw EncodingError.renderFailed
        }

        try png.write(to: url, options: .atomic)
    }

    private enum EncodingError: LocalizedError {
        case renderFailed

        var errorDescription: String? { "The Story Board could not be rendered as a PNG." }
    }
}
