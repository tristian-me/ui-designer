import Foundation

/// The project format uses block mappings and sequences with JSON-compatible inline values.
enum ProjectYAML {
    private static let reservedKeys: Set<String> = ["y", "n", "yes", "no", "true", "false", "on", "off", "null"]

    private struct Line {
        let indent: Int
        let text: String
    }

    static func encode(_ project: DesignProject) throws -> Data {
        let object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(project))

        return try Data((render(object, indent: "") + "\n").utf8)
    }

    static func decode(_ data: Data) throws -> DesignProject {
        guard let text = String(data: data, encoding: .utf8) else {
            throw CocoaError(.fileReadCorruptFile)
        }

        let lines = text.split(whereSeparator: \.isNewline).compactMap { raw -> Line? in
            let content = raw.trimmingCharacters(in: .whitespaces)

            guard !content.isEmpty, !content.hasPrefix("#"), content != "---", content != "..." else {
                return nil
            }

            return Line(indent: raw.prefix(while: { $0 == " " }).count, text: content)
        }
        var index = 0
        let object = try parse(lines, index: &index, indent: 0, depth: 0)

        guard index == lines.count else {
            throw CocoaError(.fileReadCorruptFile)
        }

        return try JSONDecoder().decode(DesignProject.self, from: JSONSerialization.data(withJSONObject: object))
    }

    private static func render(_ value: Any, indent: String) throws -> String {
        let childIndent = indent + "  "

        if let dictionary = value as? [String: Any], !dictionary.isEmpty {
            return try dictionary.keys.sorted().map { key in
                let item = dictionary[key]!
                let isPlainKey = key.range(of: "^[A-Za-z_][A-Za-z0-9_-]*$", options: .regularExpression) != nil
                    && !reservedKeys.contains(key.lowercased())
                let label = isPlainKey ? key : try inline(key)

                return try renderEntry(item, prefix: indent + label + ":", childIndent: childIndent)
            }.joined(separator: "\n")
        }

        if let array = value as? [Any], !array.isEmpty {
            return try array.map { try renderEntry($0, prefix: indent + "-", childIndent: childIndent) }
                .joined(separator: "\n")
        }

        return indent + (try inline(value))
    }

    private static func renderEntry(_ value: Any, prefix: String, childIndent: String) throws -> String {
        let block = (value as? [String: Any]).map { !$0.isEmpty }
            ?? (value as? [Any]).map { !$0.isEmpty } ?? false
        if block {
            return prefix + "\n" + (try render(value, indent: childIndent))
        }

        return prefix + " " + (try inline(value))
    }

    private static func inline(_ value: Any) throws -> String {
        let data = try JSONSerialization.data(withJSONObject: value, options: [.fragmentsAllowed, .withoutEscapingSlashes])

        return String(decoding: data, as: UTF8.self).unicodeScalars.map { scalar in
            switch scalar.value {
            case 0x7F...0x9F, 0x2028, 0x2029, 0xFFFE, 0xFFFF:
                String(format: "\\u%04x", scalar.value)
            default:
                String(scalar)
            }
        }.joined()
    }

    private static func parse(_ lines: [Line], index: inout Int, indent: Int, depth: Int) throws -> Any {
        var mapping: [String: Any] = [:]
        var sequence: [Any] = []

        guard depth < 128, index < lines.count, lines[index].indent == indent else {
            throw CocoaError(.fileReadCorruptFile)
        }

        let isSequence = lines[index].text == "-" || lines[index].text.hasPrefix("- ")

        while index < lines.count, lines[index].indent == indent {
            let text = lines[index].text
            index += 1

            if isSequence {
                guard text == "-" || text.hasPrefix("- ") else {
                    throw CocoaError(.fileReadCorruptFile)
                }

                let value = text.dropFirst().trimmingCharacters(in: .whitespaces)
                sequence.append(try parseValue(value, lines: lines, index: &index, parentIndent: indent, depth: depth))
            } else {
                guard let colon = keySeparator(in: text) else {
                    throw CocoaError(.fileReadCorruptFile)
                }

                let keyText = String(text[..<colon]).trimmingCharacters(in: .whitespaces)
                let value = text[text.index(after: colon)...].trimmingCharacters(in: .whitespaces)
                let key = keyText.hasPrefix("\"") ? try scalar(keyText) as? String : keyText

                guard let key, !key.isEmpty, mapping[key] == nil else {
                    throw CocoaError(.fileReadCorruptFile)
                }

                mapping[key] = try parseValue(value, lines: lines, index: &index, parentIndent: indent, depth: depth)
            }
        }

        return isSequence ? sequence : mapping
    }

    private static func parseValue(_ value: String, lines: [Line], index: inout Int,
                                   parentIndent: Int, depth: Int) throws -> Any {
        if !value.isEmpty {
            return try scalar(value)
        }

        guard index < lines.count, lines[index].indent > parentIndent else {
            return NSNull()
        }

        let indent = lines[index].indent

        return try parse(lines, index: &index, indent: indent, depth: depth + 1)
    }

    private static func keySeparator(in text: String) -> String.Index? {
        var quoted = false
        var escaped = false

        for index in text.indices {
            let character = text[index]

            if escaped {
                escaped = false
            } else if quoted && character == "\\" {
                escaped = true
            } else if character == "\"" {
                quoted.toggle()
            } else if character == ":" && !quoted {
                return index
            }
        }

        return nil
    }

    private static func scalar(_ value: String) throws -> Any {
        if let inline = try? JSONSerialization.jsonObject(with: Data(value.utf8), options: .fragmentsAllowed) {
            return inline
        }

        guard let first = value.first, !"\"[{&*!|>".contains(first) else {
            throw CocoaError(.fileReadCorruptFile)
        }

        return value
    }
}
