import Foundation
import Perception

@Perceptible
final class WorkbenchStore {
    static let shared = WorkbenchStore()

    private(set) var tags: [WorkbenchTag] = []
    private(set) var snippets: [Snippet] = []
    private(set) var favoritePaths: Set<String> = []
    private(set) var fileTagIDs: [String: [String]] = [:]

    private init() {
        WorkspacePaths.ensureDirectories()
        tags = Self.load([WorkbenchTag].self, from: "tags.json") ?? []
        snippets = Self.load([Snippet].self, from: "snippets.json") ?? []
        favoritePaths = Set(Self.load([String].self, from: "favorites.json") ?? [])
        fileTagIDs = Self.load([String: [String]].self, from: "file-tags.json") ?? [:]
    }

    private static func load<T: Decodable>(_ type: T.Type, from name: String) -> T? {
        let url = WorkspacePaths.supportURL.appendingPathComponent(name)
        guard let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(type, from: data)
    }

    private func save<T: Encodable>(_ value: T, to name: String) {
        WorkspacePaths.ensureDirectories()
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(value) else { return }
        try? data.write(to: WorkspacePaths.supportURL.appendingPathComponent(name), options: .atomic)
    }

    // タグ
    func tag(id: String) -> WorkbenchTag? {
        tags.first { $0.id == id }
    }

    @discardableResult
    func addTag(name: String, colorName: String) -> WorkbenchTag {
        if let existing = tags.first(where: { $0.name == name }) {
            return existing
        }
        let tag = WorkbenchTag(name: name, colorName: colorName)
        tags.append(tag)
        tags.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        save(tags, to: "tags.json")
        return tag
    }

    func renameTag(id: String, name: String, colorName: String) {
        guard let index = tags.firstIndex(where: { $0.id == id }) else { return }
        tags[index].name = name
        tags[index].colorName = colorName
        save(tags, to: "tags.json")
    }

    func deleteTag(id: String) {
        tags.removeAll { $0.id == id }
        for key in Array(fileTagIDs.keys) {
            fileTagIDs[key]?.removeAll { $0 == id }
        }
        for index in snippets.indices {
            snippets[index].tagIDs.removeAll { $0 == id }
        }
        save(tags, to: "tags.json")
        save(fileTagIDs, to: "file-tags.json")
        save(snippets, to: "snippets.json")
    }

    func tags(forRelativePath path: String) -> [WorkbenchTag] {
        (fileTagIDs[path] ?? []).compactMap { tag(id: $0) }
    }

    func setTags(_ tagIDs: [String], forRelativePath path: String) {
        if tagIDs.isEmpty {
            fileTagIDs.removeValue(forKey: path)
        } else {
            fileTagIDs[path] = tagIDs
        }
        save(fileTagIDs, to: "file-tags.json")
    }

    func moveFileMetadata(from oldPath: String, to newPath: String) {
        if favoritePaths.contains(oldPath) {
            favoritePaths.remove(oldPath)
            favoritePaths.insert(newPath)
            save(Array(favoritePaths), to: "favorites.json")
        }
        if let ids = fileTagIDs[oldPath] {
            fileTagIDs.removeValue(forKey: oldPath)
            fileTagIDs[newPath] = ids
            save(fileTagIDs, to: "file-tags.json")
        }
        let prefix = oldPath + "/"
        for key in Array(fileTagIDs.keys) where key.hasPrefix(prefix) {
            fileTagIDs[newPath + "/" + String(key.dropFirst(prefix.count))] = fileTagIDs[key]
            fileTagIDs.removeValue(forKey: key)
        }
        save(fileTagIDs, to: "file-tags.json")
    }

    func pruneMissingFiles() {
        let root = WorkspacePaths.workspaceURL
        var changed = false
        for path in Array(favoritePaths) {
            if !FileManager.default.fileExists(atPath: root.appendingPathComponent(path).path) {
                favoritePaths.remove(path)
                changed = true
            }
        }
        if changed { save(Array(favoritePaths), to: "favorites.json") }
        changed = false
        for path in Array(fileTagIDs.keys) {
            if !FileManager.default.fileExists(atPath: root.appendingPathComponent(path).path) {
                fileTagIDs.removeValue(forKey: path)
                changed = true
            }
        }
        if changed { save(fileTagIDs, to: "file-tags.json") }
    }

    // お気に入り
    func isFavorite(relativePath: String) -> Bool {
        favoritePaths.contains(relativePath)
    }

    func toggleFavorite(relativePath: String) {
        if favoritePaths.contains(relativePath) {
            favoritePaths.remove(relativePath)
        } else {
            favoritePaths.insert(relativePath)
        }
        save(Array(favoritePaths), to: "favorites.json")
    }

    // スニペット
    func upsertSnippet(_ snippet: Snippet) {
        var snippet = snippet
        snippet.updatedAt = Date()
        if let index = snippets.firstIndex(where: { $0.id == snippet.id }) {
            snippets[index] = snippet
        } else {
            snippets.append(snippet)
        }
        save(snippets, to: "snippets.json")
    }

    func deleteSnippet(id: String) {
        snippets.removeAll { $0.id == id }
        save(snippets, to: "snippets.json")
    }

    func recordSnippetUse(id: String) {
        guard let index = snippets.firstIndex(where: { $0.id == id }) else { return }
        snippets[index].useCount += 1
        snippets[index].lastUsedAt = Date()
        save(snippets, to: "snippets.json")
    }

    func replaceSnippets(_ newSnippets: [Snippet]) {
        snippets = newSnippets
        save(snippets, to: "snippets.json")
    }
}
