import Foundation

struct ProjectLocation: Codable, Equatable {
    let folderBookmark: Data
    let filename: String

    init(folder: URL, filename: String) throws {
        folderBookmark = try folder.bookmarkData(options: .withSecurityScope,
                                                 includingResourceValuesForKeys: nil, relativeTo: nil)
        self.filename = filename
    }

    func access<Result>(_ action: (URL) throws -> Result) throws -> (Result, ProjectLocation) {
        var stale = false
        let folder = try URL(resolvingBookmarkData: folderBookmark, options: [.withSecurityScope, .withoutUI],
                             relativeTo: nil, bookmarkDataIsStale: &stale)
        let accessing = folder.startAccessingSecurityScopedResource()

        defer {
            if accessing {
                folder.stopAccessingSecurityScopedResource()
            }
        }

        let refreshed = try stale ? ProjectLocation(folder: folder, filename: filename) : self

        return (try action(folder.appending(path: filename)), refreshed)
    }
}

struct RecentProject: Identifiable {
    let project: DesignProject
    let url: URL
    var location: ProjectLocation?

    var id: URL { url }
}

struct RecentProjectRow: Identifiable {
    let url: URL
    let name: String
    let entry: RecentProject?

    var id: URL { url }
    var showsFolder: Bool { entry?.location != nil || entry == nil }

    init(_ entry: RecentProject) {
        url = entry.url
        name = entry.project.name
        self.entry = entry
    }

    init(unavailable reference: ProjectReference) {
        url = reference.url
        name = reference.name ?? reference.url.deletingPathExtension().lastPathComponent
        entry = nil
    }
}

struct ProjectReference: Codable, Equatable {
    let url: URL
    let location: ProjectLocation
    var name: String?
}
