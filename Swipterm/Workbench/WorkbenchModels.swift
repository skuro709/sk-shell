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

struct FileIconStyle {
    var primary: Color
    var secondary: Color?
    var foreground: Color = .white
    var symbol: String?
    var text: String?

    init(
        primary: Color,
        secondary: Color? = nil,
        foreground: Color = .white,
        symbol: String? = nil,
        text: String? = nil
    ) {
        self.primary = primary
        self.secondary = secondary
        self.foreground = foreground
        self.symbol = symbol
        self.text = text
    }
}

enum LanguageDetector {
    static func language(forFileName name: String) -> String? {
        switch name {
        case "README", "README.md", "readme", "readme.md": return "Markdown"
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

    static func iconAssetName(forFileName name: String, isDirectory: Bool) -> String {
        if isDirectory { return "fileicon-folder" }
        if name == "Dockerfile" || name.hasPrefix("Dockerfile.") { return "fileicon-docker" }
        if name == "Makefile" || name == "makefile" || name == "GNUmakefile" { return "fileicon-make" }
        if name == ".gitignore" || name == ".gitattributes" { return "fileicon-git" }
        if name == ".env" { return "fileicon-env" }
        let ext = (name as NSString).pathExtension.lowercased()
        switch ext {
        case "py": return "fileicon-python"
        case "js", "mjs", "cjs": return "fileicon-javascript"
        case "ts", "tsx": return "fileicon-typescript"
        case "swift": return "fileicon-swift"
        case "html", "htm": return "fileicon-html"
        case "css": return "fileicon-css"
        case "c", "h": return "fileicon-c"
        case "cpp", "cc", "hpp": return "fileicon-cpp"
        case "rs": return "fileicon-rust"
        case "go": return "fileicon-go"
        case "java": return "fileicon-java"
        case "kt": return "fileicon-kotlin"
        case "rb": return "fileicon-ruby"
        case "php": return "fileicon-php"
        case "sql": return "fileicon-sql"
        case "sh", "bash", "zsh": return "fileicon-shell"
        case "md", "markdown": return "fileicon-markdown"
        case "json": return "fileicon-json"
        case "yml", "yaml": return "fileicon-yaml"
        case "toml": return "fileicon-toml"
        case "xml": return "fileicon-xml"
        case "plist": return "fileicon-plist"
        case "svg": return "fileicon-svg"
        case "png", "jpg", "jpeg", "gif", "heic", "webp", "bmp", "tiff": return "fileicon-image"
        case "pdf": return "fileicon-pdf"
        case "zip", "ipa", "tar", "gz", "tgz", "xz", "7z": return "fileicon-archive"
        case "mp3", "wav", "m4a", "aac", "flac": return "fileicon-audio"
        case "mp4", "mov", "m4v": return "fileicon-video"
        case "txt", "log": return "fileicon-text"
        default: return "fileicon-other"
        }
    }

    static func symbolName(forFileName name: String, isDirectory: Bool) -> String {
        if isDirectory { return "folder.fill" }
        let ext = (name as NSString).pathExtension.lowercased()
        switch ext {
        case "png", "jpg", "jpeg", "gif", "heic", "webp", "bmp", "tiff": return "photo.fill"
        case "svg": return "scribble.variable"
        case "pdf": return "doc.richtext.fill"
        case "zip", "ipa", "tar", "gz", "tgz", "xz", "7z": return "archivebox.fill"
        case "mp3", "wav", "m4a", "aac", "flac": return "music.note"
        case "mp4", "mov", "m4v": return "film.fill"
        case "md", "markdown": return "doc.text.fill"
        case "txt", "log": return "doc.plaintext.fill"
        case "html", "htm": return "globe"
        case "css": return "paintbrush.fill"
        case "js", "mjs", "cjs", "ts", "tsx": return "curlybraces"
        case "json", "yml", "yaml", "toml", "xml", "plist": return "list.bullet.rectangle.fill"
        case "py": return "chevron.left.forwardslash.chevron.right"
        case "swift": return "swift"
        case "sh", "bash", "zsh": return "terminal.fill"
        case "sql": return "cylinder.fill"
        case "gitignore", "gitattributes": return "arrow.triangle.branch"
        default:
            if name == "Dockerfile" || name.hasPrefix("Dockerfile.") { return "shippingbox.fill" }
            if name == "Makefile" || name == "makefile" { return "hammer.fill" }
            return language(forFileName: name) != nil ? "chevron.left.forwardslash.chevron.right" : "doc.fill"
        }
    }

    static func color(forFileName name: String, isDirectory: Bool) -> Color {
        iconStyle(forFileName: name, isDirectory: isDirectory).primary
    }

    // 言語や形式のモチーフ色をタイル背景にし、無理な記号は略称文字に置き換える
    static func iconStyle(forFileName name: String, isDirectory: Bool) -> FileIconStyle {
        if isDirectory {
            return FileIconStyle(primary: rgb(0, 122, 255), symbol: "folder.fill")
        }
        if name == "Dockerfile" || name.hasPrefix("Dockerfile.") {
            return FileIconStyle(primary: rgb(13, 183, 237), secondary: rgb(0, 84, 153), symbol: "shippingbox.fill")
        }
        if name == "Makefile" || name == "makefile" || name == "GNUmakefile" {
            return FileIconStyle(primary: rgb(60, 60, 67), symbol: "hammer.fill")
        }
        if name == ".gitignore" || name == ".gitattributes" {
            return FileIconStyle(primary: rgb(240, 80, 50), symbol: "arrow.triangle.branch")
        }
        if name == ".env" {
            return FileIconStyle(primary: rgb(236, 212, 63), foreground: .black, text: "env")
        }
        let ext = (name as NSString).pathExtension.lowercased()
        switch ext {
        case "html", "htm":
            return FileIconStyle(primary: rgb(227, 76, 38), secondary: rgb(240, 101, 41), symbol: "globe")
        case "css":
            return FileIconStyle(primary: rgb(21, 114, 182), secondary: rgb(51, 169, 220), text: "CSS")
        case "js", "mjs", "cjs":
            return FileIconStyle(primary: rgb(247, 223, 30), foreground: .black, text: "JS")
        case "ts", "tsx":
            return FileIconStyle(primary: rgb(49, 120, 198), text: "TS")
        case "py":
            return FileIconStyle(primary: rgb(55, 118, 171), secondary: rgb(255, 212, 59), text: "Py")
        case "swift":
            return FileIconStyle(primary: rgb(240, 81, 56), secondary: rgb(245, 124, 0), symbol: "swift")
        case "sh", "bash", "zsh":
            return FileIconStyle(primary: rgb(28, 28, 30), foreground: rgb(52, 199, 89), symbol: "terminal.fill")
        case "sql":
            return FileIconStyle(primary: rgb(0, 105, 175), secondary: rgb(0, 170, 220), symbol: "cylinder.fill")
        case "md", "markdown":
            return FileIconStyle(primary: rgb(0, 0, 0), secondary: rgb(60, 60, 67), text: "M↓")
        case "json":
            return FileIconStyle(primary: rgb(40, 44, 52), foreground: rgb(247, 223, 30), symbol: "curlybraces")
        case "yml", "yaml":
            return FileIconStyle(primary: rgb(203, 23, 30), symbol: "list.bullet.rectangle.fill")
        case "toml":
            return FileIconStyle(primary: rgb(156, 66, 33), symbol: "list.bullet.rectangle.fill")
        case "xml":
            return FileIconStyle(primary: rgb(242, 101, 34), symbol: "chevron.left.forwardslash.chevron.right")
        case "plist":
            return FileIconStyle(primary: rgb(142, 142, 147), symbol: "list.bullet.rectangle.fill")
        case "go":
            return FileIconStyle(primary: rgb(0, 173, 216), text: "Go")
        case "rs":
            return FileIconStyle(primary: rgb(0, 0, 0), secondary: rgb(222, 74, 0), text: "Rs")
        case "java":
            return FileIconStyle(primary: rgb(0, 115, 150), secondary: rgb(237, 139, 0), symbol: "cup.and.saucer.fill")
        case "kt":
            return FileIconStyle(primary: rgb(127, 82, 255), secondary: rgb(229, 115, 115), text: "K")
        case "rb":
            return FileIconStyle(primary: rgb(204, 52, 45), symbol: "diamond.fill")
        case "php":
            return FileIconStyle(primary: rgb(119, 123, 180), text: "php")
        case "c", "h":
            return FileIconStyle(primary: rgb(168, 185, 204), foreground: rgb(0, 89, 156), text: "C")
        case "cpp", "cc", "hpp":
            return FileIconStyle(primary: rgb(0, 89, 156), text: "C++")
        case "png", "jpg", "jpeg", "gif", "heic", "webp", "bmp", "tiff":
            return FileIconStyle(primary: rgb(175, 82, 222), symbol: "photo.fill")
        case "svg":
            return FileIconStyle(primary: rgb(255, 180, 59), secondary: rgb(0, 0, 0), symbol: "scribble.variable")
        case "pdf":
            return FileIconStyle(primary: rgb(236, 28, 36), symbol: "doc.richtext.fill")
        case "zip", "ipa", "tar", "gz", "tgz", "xz", "7z":
            return FileIconStyle(primary: rgb(255, 149, 0), symbol: "archivebox.fill")
        case "mp3", "wav", "m4a", "aac", "flac":
            return FileIconStyle(primary: rgb(255, 45, 85), symbol: "music.note")
        case "mp4", "mov", "m4v":
            return FileIconStyle(primary: rgb(88, 86, 214), symbol: "film.fill")
        case "txt", "log":
            return FileIconStyle(primary: rgb(142, 142, 147), symbol: "doc.plaintext.fill")
        default:
            if language(forFileName: name) != nil {
                return FileIconStyle(
                    primary: rgb(99, 99, 102),
                    symbol: "chevron.left.forwardslash.chevron.right"
                )
            }
            return FileIconStyle(primary: rgb(174, 174, 178), symbol: "doc.fill")
        }
    }

    private static func rgb(_ red: Double, _ green: Double, _ blue: Double) -> Color {
        Color(red: red / 255, green: green / 255, blue: blue / 255)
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