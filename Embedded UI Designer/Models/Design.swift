import Foundation

struct DisplaySettings: Codable, Equatable {
    var width = 320
    var height = 240
    var shape: DisplayShape = .rectangular
    var depth: ColorDepth = .rgb565

    var isValid: Bool {
        (1...4096).contains(width) && (1...4096).contains(height)
            && (shape == .rectangular || width == height)
    }

    var dimensions: String { "\(width) × \(height) px" }
}

struct DesignProject: Codable, Equatable, Identifiable {
    var version = 1
    var id = UUID()
    var name: String
    var display: DisplaySettings
    var style: ProjectStyle?
    var widgetStyles: [WidgetStyle]?
    var storyBoard: [StoryBoardPlacement]?
    var screens = [DesignScreen(name: "Home", screenID: "home")]
    var modified = Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded(.down))

    var isValid: Bool {
        let screenIDs = screens.compactMap(\.screenID)

        return version == 1 && display.isValid && !name.isEmpty && !screens.isEmpty
            && Set(screens.map(\.id)).count == screens.count
            && Set(screenIDs).count == screenIDs.count
            && screens.allSatisfy(\.isValid)
    }
}

struct DesignScreen: Codable, Equatable, Identifiable {
    var id = UUID()
    var name: String
    // Older project files derive their export name from the screen name.
    var screenID: String?
    var backgroundColor: Int?
    var widgets: [Widget] = []

    static func isValidID(_ value: String) -> Bool {
        value.range(of: #"^[A-Za-z_][A-Za-z0-9_]{0,63}\z"#, options: .regularExpression) != nil
    }

    static func suggestedID(for name: String) -> String {
        let prefix = "screen_"
        let slug = name.folding(options: .diacriticInsensitive, locale: Locale(identifier: "en_US_POSIX"))
            .lowercased()
            .replacingOccurrences(of: "[^a-z0-9]+", with: "_", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "_"))
        guard !slug.isEmpty else {
            return ""
        }

        return prefix + slug.prefix(64 - prefix.count)
    }

    var isValid: Bool {
        let flattened = widgets.flatMap(\.descendants)

        return (screenID.map(Self.isValidID) ?? true)
            && Set(flattened.map(\.id)).count == flattened.count
            && flattened.allSatisfy {
                (1...4096).contains($0.width) && (1...4096).contains($0.height)
                    && (-4096...4096).contains($0.x) && (-4096...4096).contains($0.y)
                    && ($0.kind.canContainWidgets || $0.children.isEmpty)
            }
    }
}

struct Widget: Codable, Equatable, Identifiable {
    var id = UUID()
    var kind: WidgetKind
    var name = ""
    var x: Int
    var y: Int
    var width: Int
    var height: Int
    var text: String
    var placeholder = ""
    var oneLine = false
    var longMode: LabelLongMode = .wrap
    var checked = false
    var minimum = 0
    var maximum = 100
    var value = 50
    var brightness = 255
    var color = 0x378AFA
    var background: Int?
    var textColor: Int?
    var cellBackground: Int?
    var cellTextColor: Int?
    var font: ProjectStyle.Font?
    var radius: Int?
    var padding: Int?
    var hidden = false
    var disabled = false
    var children: [Widget] = []
    var properties: [String: String]?
    var tileRow: Int?
    var tileColumn: Int?
    var destinationScreenID: UUID?

    init(kind: WidgetKind, availableWidth: Int, availableHeight: Int) {
        let size = kind.size
        self.kind = kind
        width = min(size.width, availableWidth)
        height = min(size.height, availableHeight)
        x = (availableWidth - width) / 2
        y = (availableHeight - height) / 2
        text = kind == .textArea ? "" : kind.title
    }

    var title: String { name.isEmpty ? kind.title : name }
    var descendants: [Widget] { [self] + children.flatMap(\.descendants) }
    var range: ClosedRange<Int> { min(minimum, maximum)...max(minimum, maximum) }

    func duplicate() -> Widget {
        var copy = self

        copy.id = UUID()
        copy.name = ""
        copy.children = children.map { $0.duplicate() }

        return copy
    }
}
