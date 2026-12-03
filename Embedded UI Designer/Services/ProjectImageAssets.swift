import AppKit

enum ProjectImageAssets {
    static func importImage(at source: URL, beside project: URL) throws -> String {
        let directory = assetsDirectory(beside: project)
        let stem = source.deletingPathExtension().lastPathComponent.replacingOccurrences(of: "\\", with: "-")
        let accessing = source.startAccessingSecurityScopedResource()
        var index = 1

        defer {
            if accessing {
                source.stopAccessingSecurityScopedResource()
            }
        }

        guard let image = NSImage(contentsOf: source),
              let bitmap = image.tiffRepresentation.flatMap(NSBitmapImageRep.init(data:)),
              let data = bitmap.representation(using: .png, properties: [:]) else {
            throw CocoaError(.fileReadCorruptFile, userInfo: [NSURLErrorKey: source])
        }

        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        while true {
            let filename = index == 1 ? "\(stem).png" : "\(stem)-\(index).png"
            let destination = directory.appending(path: filename)

            do {
                try data.write(to: destination, options: .withoutOverwriting)

                return filename
            } catch let error as CocoaError where error.code == .fileWriteFileExists {
                index += 1
            }
        }
    }

    static func preview(named filename: String, beside project: URL) -> NSImage? {
        return data(named: filename, beside: project).flatMap(NSImage.init(data:))
    }

    private static func data(named filename: String, beside project: URL) -> Data? {
        guard !filename.isEmpty, filename == URL(fileURLWithPath: filename).lastPathComponent else {
            return nil
        }

        let url = assetsDirectory(beside: project).appending(path: filename)

        return try? Data(contentsOf: url)
    }

    private static func assetsDirectory(beside project: URL) -> URL {
        project.deletingLastPathComponent().appending(path: "assets", directoryHint: .isDirectory)
    }
}
