import Foundation

enum LVGLExportFiles {
    static func write(_ files: [String: String], named stem: String, into destination: URL) throws -> URL {
        let manager = FileManager.default
        var folder = destination.appending(path: stem, directoryHint: .isDirectory)
        var suffix = 2

        while manager.fileExists(atPath: folder.path) {
            folder = destination.appending(path: "\(stem)_\(suffix)", directoryHint: .isDirectory)
            suffix += 1
        }

        try manager.createDirectory(at: folder, withIntermediateDirectories: false)

        do {
            for (path, contents) in files {
                let file = folder.appending(path: path)
                try manager.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                try Data(contents.utf8).write(to: file, options: .atomic)
            }
        } catch {
            try? manager.removeItem(at: folder)

            throw error
        }
        return folder
    }

    static func identifier(_ text: String) -> String {
        let characters = text.lowercased().unicodeScalars.map { scalar in
            switch scalar.value {
            case 48...57, 97...122: Character(scalar)
            default: Character("_")
            }
        }
        let slug = String(characters.prefix(64)).split(separator: "_").joined(separator: "_")

        guard let first = slug.first else {
            return "layout"
        }

        return first.isNumber ? "ui_\(slug)" : slug
    }

    static func stringLiteral(_ value: String) -> String {
        let escaped = value.utf8.filter { $0 != 0 }.map { byte in
            switch byte {
            case 34: "\\\""
            case 92: "\\\\"
            case 32...62, 64...91, 93...126: String(UnicodeScalar(byte))
            default: String(format: "\\%03o", Int(byte))
            }
        }.joined()

        return "\"" + escaped + "\""
    }
}
