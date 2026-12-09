import Foundation

struct ProjectFiles {
    let directory: URL

    static var library: Self {
        Self(directory: URL.applicationSupportDirectory.appending(path: "Embedded UI Designer/Projects"))
    }

    func projects() throws -> [DesignProject] {
        try libraryEntries().map(\.project)
    }

    func libraryEntries() throws -> [RecentProject] {
        let manager = FileManager.default
        let urls: [URL]

        guard manager.fileExists(atPath: directory.path) else {
            return []
        }

        urls = try manager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)

        return urls.compactMap { url in
            guard let project = try? read(url) else {
                return nil
            }

            return RecentProject(project: project, url: url)
        }.sorted { $0.project.modified > $1.project.modified }
    }

    static func yamlFilename(_ input: String) -> String? {
        let name = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let invalid = CharacterSet(charactersIn: "/:").union(.controlCharacters)

        guard !name.isEmpty, !name.hasPrefix("."), name.rangeOfCharacter(from: invalid) == nil else {
            return nil
        }

        let lower = name.lowercased()
        let filename = lower.hasSuffix(".yaml") || lower.hasSuffix(".yml") ? name : name + ".yaml"

        return filename.utf8.count <= 255 ? filename : nil
    }

    func create(_ project: DesignProject, in folder: URL, filename: String,
                firmware: ESPIDFProjectOptions,
                generator: URL? = Bundle.main.url(forResource: "generate_lvgl", withExtension: "py")) throws -> URL {
        guard let filename = Self.yamlFilename(filename) else {
            throw CocoaError(.fileWriteInvalidFileName)
        }

        let url = folder.appending(path: filename)
        let script = folder.appending(path: "generate_lvgl.py")

        let manager = FileManager.default
        let scaffold = try ESPIDFProject.files(filename: filename, display: project.display, options: firmware)
        var created: [URL] = []

        do {
            try write(project, to: url, options: .withoutOverwriting)
            created.append(url)

            let main = folder.appending(path: "main", directoryHint: .isDirectory)
            try manager.createDirectory(at: main, withIntermediateDirectories: false)
            created.append(main)

            for (path, contents) in scaffold {
                let target = folder.appending(path: path)
                try Data(contents.utf8).write(to: target, options: .withoutOverwriting)
                created.append(target)
            }

            try installGenerator(from: generator, to: script)
        } catch {
            for target in created.reversed() {
                if target.hasDirectoryPath {
                    // Only remove the directory if it is still empty.
                    _ = rmdir(target.path)
                } else {
                    try? manager.removeItem(at: target)
                }
            }

            throw error
        }
        return url
    }

    private func installGenerator(from source: URL?, to target: URL) throws {
        let resolved = target.resolvingSymlinksInPath()

        if (try? resolved.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true {
            return
        }

        guard let source else {
            throw CocoaError(.fileReadNoSuchFile, userInfo: [NSLocalizedDescriptionKey: "The bundled LVGL generator is missing."])
        }

        let data = try Data(contentsOf: source)

        do {
            try data.write(to: target, options: .withoutOverwriting)
        } catch let error as CocoaError where error.code == .fileWriteFileExists {
            let current = target.resolvingSymlinksInPath()

            guard (try? current.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else {
                throw error
            }
        }
    }

    func projectFilename(for project: DesignProject) -> String {
        let name = project.name.replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: CharacterSet(charactersIn: "."))
        let stem = name.isEmpty ? "Layout" : String(name.prefix(60))

        return "\(stem).yaml"
    }

    func read(_ url: URL) throws -> DesignProject {
        guard ["yaml", "yml"].contains(url.pathExtension.lowercased()) else {
            throw CocoaError(.fileReadUnknown)
        }

        let project = try ProjectYAML.decode(Data(contentsOf: url))

        guard project.isValid else {
            throw CocoaError(.fileReadCorruptFile)
        }

        return project
    }

    func save(_ project: DesignProject) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try write(project, to: directory.appending(path: "\(project.id.uuidString).yaml"))
    }

    func write(_ project: DesignProject, to url: URL, options: Data.WritingOptions = .atomic) throws {
        try ProjectYAML.encode(project).write(to: url, options: options)
    }
}
