import Foundation
import SwiftUI

struct WorkbenchTag: Codable, Identifiable, Hashable {
    var id: String = UUID().uuidString
    var name: String
    var colorName: String = "blue"

    var color: Color {
        switch colorName {
        case "red": .red
        case "orange": .orange
        case "yellow": .yellow
        case "green": .green
        case "teal": .teal
        case "purple": .purple
        case "pink": .pink
        case "gray": .gray
        default: .blue
        }
    }

    static let colorNames = ["red", "orange", "yellow", "green", "teal", "blue", "purple", "pink", "gray"]
}

struct Snippet: Codable, Identifiable, Hashable {
    var id: String = UUID().uuidString
    var title: String
    var body: String
    var detail: String = ""
    var language: String = "Shell"
    var tagIDs: [String] = []
    var isFavorite: Bool = false
    var useCount: Int = 0
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    var lastUsedAt: Date?

    static let languages = ["Shell", "Python", "JavaScript", "SQL", "Docker", "Git", "Markdown", "Other"]
}

enum LanguageDetector {
    static func language(forFileName name: String) -> String? {
        switch name {
        case "Dockerfile", "dockerfile": return "Docker"
        case "Makefile", "makefile", "GNUmakefile": return "Make"
        case ".gitignore", ".gitattributes": return "Git"
        case ".env": return "Env"
        default: break
        }
        if name.hasPrefix("Dockerfile.") { return "Docker" }
        let ext = (name as NSString).pathExtension.lowercased()
        switch ext {
        case "py": return "Python"
        case "js", "mjs", "cjs": return "JavaScript"
        case "ts", "tsx": return "TypeScript"
        case "swift": return "Swift"
        case "sql": return "SQL"
        case "sh", "bash", "zsh": return "Shell"
        case "md", "markdown": return "Markdown"
        case "html", "htm": return "HTML"
        case "css": return "CSS"
        case "json": return "JSON"
        case "yml", "yaml": return "YAML"
        case "toml": return "TOML"
        case "c", "h": return "C"
        case "cpp", "cc", "hpp": return "C++"
        case "go": return "Go"
        case "rs": return "Rust"
        case "java": return "Java"
        case "kt": return "Kotlin"
        case "rb": return "Ruby"
        case "php": return "PHP"
        case "svg": return "SVG"
        case "xml": return "XML"
        default: return nil
        }
    }

    static func symbolName(forFileName name: String, isDirectory: Bool) -> String {
        if isDirectory { return "folder" }
        let ext = (name as NSString).pathExtension.lowercased()
        switch ext {
        case "png", "jpg", "jpeg", "gif", "heic", "webp", "svg": return "photo"
        case "pdf": return "doc.richtext"
        case "zip", "ipa", "tar", "gz", "tgz", "xz", "7z": return "archivebox"
        case "mp3", "wav", "m4a": return "music.note"
        case "mp4", "mov": return "film"
        case "md", "markdown", "txt": return "doc.text"
        default:
            return language(forFileName: name) != nil ? "chevron.left.forwardslash.chevron.right" : "doc"
        }
    }
}

struct PlaceholderField: Identifiable, Hashable {
    var name: String
    var defaultValue: String
    var id: String { name }
}

enum PlaceholderParser {
    private static var regex: NSRegularExpression? {
        try? NSRegularExpression(pattern: "\\{\\{\\s*([^}:]+?)\\s*(?::([^}]*))?\\}\\}")
    }

    static func fields(in text: String) -> [PlaceholderField] {
        guard let regex else { return [] }
        var seen: [String: PlaceholderField] = [:]
        var order: [String] = []
        let range = NSRange(text.startIndex..., in: text)
        for match in regex.matches(in: text, range: range) {
            guard let nameRange = Range(match.range(at: 1), in: text) else { continue }
            let name = String(text[nameRange])
            if seen[name] == nil {
                var defaultValue = ""
                if match.range(at: 2).location != NSNotFound,
                   let valueRange = Range(match.range(at: 2), in: text) {
                    defaultValue = String(text[valueRange])
                }
                seen[name] = PlaceholderField(name: name, defaultValue: defaultValue)
                order.append(name)
            }
        }
        return order.compactMap { seen[$0] }
    }

    static func render(_ text: String, values: [String: String]) -> String {
        guard let regex else { return text }
        var result = ""
        var lastEnd = text.startIndex
        let range = NSRange(text.startIndex..., in: text)
        for match in regex.matches(in: text, range: range) {
            guard let matchRange = Range(match.range, in: text),
                  let nameRange = Range(match.range(at: 1), in: text) else { continue }
            result += text[lastEnd ..< matchRange.lowerBound]
            let name = String(text[nameRange])
            var fallback = ""
            if match.range(at: 2).location != NSNotFound,
               let valueRange = Range(match.range(at: 2), in: text) {
                fallback = String(text[valueRange])
            }
            let value = values[name] ?? ""
            result += value.isEmpty ? fallback : value
            lastEnd = matchRange.upperBound
        }
        result += text[lastEnd...]
        return result
    }
}

enum WorkspacePaths {
    static var documentsURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    static var workspaceURL: URL {
        documentsURL.appendingPathComponent("Workspace", isDirectory: true)
    }

    static var supportURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("sk-shell", isDirectory: true)
    }

    static var trashURL: URL {
        supportURL.appendingPathComponent("Trash", isDirectory: true)
    }

    @discardableResult
    static func ensureDirectories() -> URL {
        try? FileManager.default.createDirectory(at: workspaceURL, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: supportURL, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: trashURL, withIntermediateDirectories: true)
        return workspaceURL
    }

    static func relativePath(for url: URL) -> String {
        let root = workspaceURL.standardizedFileURL.path
        let path = url.standardizedFileURL.path
        if path == root { return "" }
        if path.hasPrefix(root + "/") {
            return String(path.dropFirst(root.count + 1))
        }
        return url.lastPathComponent
    }

    static func guestPath(for url: URL) -> String {
        let relative = relativePath(for: url)
        return relative.isEmpty ? "/workspace" : "/workspace/" + relative
    }

    static func shellQuoted(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
