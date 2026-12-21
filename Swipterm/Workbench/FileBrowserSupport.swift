import Perception
import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

// MARK: - モデル

struct FileItem: Identifiable, Hashable {
    var url: URL
    var name: String
    var isDirectory: Bool
    var size: Int64
    var modified: Date
    var relativePath: String
    var childCount: Int?
    var excerpt: String?

    var id: String { relativePath }
    var pathExtension: String { (name as NSString).pathExtension.lowercased() }
    var isArchive: Bool { pathExtension == "zip" || pathExtension == "ipa" }
    var language: String? { LanguageDetector.language(forFileName: name) }
    var symbolName: String { LanguageDetector.symbolName(forFileName: name, isDirectory: isDirectory) }
    var iconColor: Color { LanguageDetector.color(forFileName: name, isDirectory: isDirectory) }
}

struct FileIconView: View {
    let name: String
    let isDirectory: Bool
    var size: CGFloat = 34

    var body: some View {
        if let image = UIImage(named: LanguageDetector.iconAssetName(forFileName: name, isDirectory: isDirectory)) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: size * 0.26, style: .continuous))
        } else {
            fallback
        }
    }

    private var fallback: some View {
        let style = LanguageDetector.iconStyle(forFileName: name, isDirectory: isDirectory)
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [style.primary, style.secondary ?? style.primary],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            if let text = style.text {
                Text(verbatim: text)
                    .font(.system(
                        size: size * (text.count >= 3 ? 0.34 : 0.46),
                        weight: .bold,
                        design: .rounded
                    ))
                    .foregroundStyle(style.foreground)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            } else if let symbol = style.symbol {
                Image(systemName: symbol)
                    .font(.system(size: size * 0.52, weight: .semibold))
                    .foregroundStyle(style.foreground)
            }
        }
        .frame(width: size, height: size)
    }
}
enum FileSortOrder: String, CaseIterable {
    case name
    case date
    case size

    func label(_ settings: WorkbenchSettings) -> String {
        switch self {
        case .name: return settings.text("名前", "Name")
        case .date: return settings.text("更新日", "Date")
        case .size: return settings.text("サイズ", "Size")
        }
    }
}

struct FileTemplate: Identifiable {
    var id: String
    var labelJA: String
    var labelEN: String
    var defaultName: String
    var content: String

    static let all: [FileTemplate] = [
        FileTemplate(
            id: "python", labelJA: "Python", labelEN: "Python", defaultName: "main.py",
            content: "#!/usr/bin/env python3\n\n\ndef main():\n    print(\"Hello\")\n\n\nif __name__ == \"__main__\":\n    main()\n"
        ),
        FileTemplate(
            id: "javascript", labelJA: "JavaScript", labelEN: "JavaScript", defaultName: "main.js",
            content: "function main() {\n  console.log(\"Hello\");\n}\n\nmain();\n"
        ),
        FileTemplate(
            id: "html", labelJA: "HTML", labelEN: "HTML", defaultName: "index.html",
            content: "<!DOCTYPE html>\n<html lang=\"ja\">\n<head>\n<meta charset=\"utf-8\">\n<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">\n<title>Title</title>\n</head>\n<body>\n<h1>Hello</h1>\n</body>\n</html>\n"
        ),
        FileTemplate(
            id: "sql", labelJA: "SQL", labelEN: "SQL", defaultName: "query.sql",
            content: "SELECT *\nFROM table_name\nWHERE id = 1;\n"
        ),
        FileTemplate(
            id: "shell", labelJA: "Shell", labelEN: "Shell", defaultName: "script.sh",
            content: "#!/bin/sh\nset -eu\n\necho \"Hello\"\n"
        ),
        FileTemplate(
            id: "dockerfile", labelJA: "Dockerfile", labelEN: "Dockerfile", defaultName: "Dockerfile",
            content: "FROM alpine:latest\n\nWORKDIR /app\nCOPY . .\n\nCMD [\"sh\"]\n"
        ),
        FileTemplate(
            id: "readme", labelJA: "Markdown（README）", labelEN: "Markdown (README)", defaultName: "README.md",
            content: "# Title\n\n## 概要\n\nここに説明を書きます。\n"
        ),
        FileTemplate(
            id: "gitignore", labelJA: ".gitignore", labelEN: ".gitignore", defaultName: ".gitignore",
            content: ".DS_Store\n*.log\nnode_modules/\n__pycache__/\n.env\n"
        ),
    ]
}

// MARK: - ファイル操作

enum FileOps {
    static var fileManager: FileManager { .default }

    static func item(for url: URL) -> FileItem? {
        let values = try? url.resourceValues(forKeys: [
            .isDirectoryKey, .fileSizeKey, .contentModificationDateKey,
        ])
        guard let values else { return nil }
        let isDirectory = values.isDirectory == true
        var childCount: Int?
        if isDirectory {
            childCount = (try? fileManager.contentsOfDirectory(atPath: url.path))?.count
        }
        return FileItem(
            url: url,
            name: url.lastPathComponent,
            isDirectory: isDirectory,
            size: Int64(values.fileSize ?? 0),
            modified: values.contentModificationDate ?? .distantPast,
            relativePath: WorkspacePaths.relativePath(for: url),
            childCount: childCount,
            excerpt: nil
        )
    }

    static func contents(of directory: URL, showHidden: Bool) -> [FileItem] {
        let urls = (try? fileManager.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: nil, options: []
        )) ?? []
        return urls
            .filter { showHidden || !$0.lastPathComponent.hasPrefix(".") }
            .compactMap { item(for: $0) }
    }

    // ワークスペース全体（または指定フォルダ以下）を再帰的に集める
    static func recursiveItems(under directory: URL, showHidden: Bool) -> [FileItem] {
        var options: FileManager.DirectoryEnumerationOptions = []
        if !showHidden { options.insert(.skipsHiddenFiles) }
        guard let enumerator = fileManager.enumerator(
            at: directory, includingPropertiesForKeys: nil, options: options
        ) else { return [] }
        var items: [FileItem] = []
        for case let url as URL in enumerator {
            if !showHidden, url.lastPathComponent.hasPrefix(".") { continue }
            if let item = item(for: url) {
                items.append(item)
            }
        }
        return items
    }

    static func sorted(_ items: [FileItem], by order: FileSortOrder) -> [FileItem] {
        items.sorted { lhs, rhs in
            if lhs.isDirectory != rhs.isDirectory { return lhs.isDirectory }
            switch order {
            case .name:
                return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
            case .date:
                if lhs.modified != rhs.modified { return lhs.modified > rhs.modified }
                return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
            case .size:
                let lhsSize = lhs.isDirectory ? Int64(lhs.childCount ?? 0) : lhs.size
                let rhsSize = rhs.isDirectory ? Int64(rhs.childCount ?? 0) : rhs.size
                if lhsSize != rhsSize { return lhsSize > rhsSize }
                return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
            }
        }
    }

    static func isValidName(_ name: String) -> Bool {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        return !trimmed.isEmpty && trimmed != "." && trimmed != ".." && !trimmed.contains("/")
    }

    // 同名があれば "名前 2.拡張子" のようにずらす
    static func uniqueURL(in directory: URL, name: String) -> URL {
        let candidate = directory.appendingPathComponent(name)
        guard fileManager.fileExists(atPath: candidate.path) else { return candidate }
        let ext = (name as NSString).pathExtension
        let base = ext.isEmpty ? name : String(name.dropLast(ext.count + 1))
        var number = 2
        while true {
            let newName = ext.isEmpty ? "\(base) \(number)" : "\(base) \(number).\(ext)"
            let url = directory.appendingPathComponent(newName)
            if !fileManager.fileExists(atPath: url.path) { return url }
            number += 1
        }
    }

    static func createFolder(in directory: URL, name: String) throws {
        try fileManager.createDirectory(
            at: directory.appendingPathComponent(name), withIntermediateDirectories: false
        )
    }

    static func createFile(in directory: URL, name: String, content: String) throws {
        let destination = directory.appendingPathComponent(name)
        if fileManager.fileExists(atPath: destination.path) {
            throw CocoaError(.fileWriteFileExists)
        }
        try Data(content.utf8).write(to: destination, options: [.atomic])
    }

    static func rename(_ item: FileItem, to newName: String) throws {
        let destination = item.url.deletingLastPathComponent().appendingPathComponent(newName)
        try fileManager.moveItem(at: item.url, to: destination)
        WorkbenchStore.shared.moveFileMetadata(
            from: item.relativePath, to: WorkspacePaths.relativePath(for: destination)
        )
    }

    static func duplicate(_ item: FileItem) throws {
        let settings = WorkbenchSettings.shared
        let ext = (item.name as NSString).pathExtension
        let base = ext.isEmpty ? item.name : String(item.name.dropLast(ext.count + 1))
        let suffix = settings.text(" のコピー", " copy")
        let copyName = ext.isEmpty ? base + suffix : base + suffix + "." + ext
        let destination = uniqueURL(in: item.url.deletingLastPathComponent(), name: copyName)
        try fileManager.copyItem(at: item.url, to: destination)
    }

    static func move(_ item: FileItem, to directory: URL) throws {
        let destination = uniqueURL(in: directory, name: item.name)
        guard destination.standardizedFileURL.path != item.url.standardizedFileURL.path else { return }
        try fileManager.moveItem(at: item.url, to: destination)
        WorkbenchStore.shared.moveFileMetadata(
            from: item.relativePath, to: WorkspacePaths.relativePath(for: destination)
        )
    }

    // items を destination フォルダに ZIP として作り、作った URL を返す
    @discardableResult
    static func compress(_ items: [FileItem], into directory: URL) throws -> URL {
        let baseName: String
        if items.count == 1 {
            let name = items[0].name
            let ext = (name as NSString).pathExtension
            baseName = ext.isEmpty ? name : String(name.dropLast(ext.count + 1))
        } else {
            baseName = "Archive"
        }
        let destination = uniqueURL(in: directory, name: baseName + ".zip")
        do {
            try ZipArchive.write(items: items.map(\.url), to: destination)
        } catch {
            try? fileManager.removeItem(at: destination)
            throw error
        }
        return destination
    }

    // アーカイブの隣に同名フォルダを作って展開し、その URL を返す
    @discardableResult
    static func unzip(_ item: FileItem) throws -> URL {
        let ext = (item.name as NSString).pathExtension
        let baseName = ext.isEmpty ? item.name : String(item.name.dropLast(ext.count + 1))
        let directory = item.url.deletingLastPathComponent()
        let destination = uniqueURL(in: directory, name: baseName)
        do {
            try ZipArchive.extract(archive: item.url, to: destination)
        } catch {
            try? fileManager.removeItem(at: destination)
            throw error
        }
        return destination
    }

    static func importFiles(_ urls: [URL], into directory: URL) throws {
        for url in urls {
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            let destination = uniqueURL(in: directory, name: url.lastPathComponent)
            try fileManager.copyItem(at: url, to: destination)
        }
    }

    static func saveImportedData(_ data: Data, name: String, into directory: URL) throws {
        let destination = uniqueURL(in: directory, name: name)
        try data.write(to: destination, options: [.atomic])
    }

    static func formatSize(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    static func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        formatter.locale = WorkbenchSettings.shared.locale ?? .current
        return formatter.string(from: date)
    }
}

// MARK: - ゴミ箱

struct TrashRecord: Codable {
    var originalRelativePath: String
    var name: String
    var deletedAt: Date
    var tagIDs: [String] = []
    var wasFavorite: Bool = false
}

struct TrashItem: Identifiable {
    var url: URL
    var record: TrashRecord
    var isDirectory: Bool
    var size: Int64

    var id: String { url.lastPathComponent }
}

enum TrashOps {
    private static var indexURL: URL {
        WorkspacePaths.trashURL.appendingPathComponent("index.json")
    }

    private static func loadIndex() -> [String: TrashRecord] {
        guard let data = try? Data(contentsOf: indexURL) else { return [:] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([String: TrashRecord].self, from: data)) ?? [:]
    }

    private static func saveIndex(_ index: [String: TrashRecord]) {
        WorkspacePaths.ensureDirectories()
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(index) {
            try? data.write(to: indexURL, options: [.atomic])
        }
    }

    static func moveToTrash(_ item: FileItem) throws {
        WorkspacePaths.ensureDirectories()
        let store = WorkbenchStore.shared
        let record = TrashRecord(
            originalRelativePath: item.relativePath,
            name: item.name,
            deletedAt: Date(),
            tagIDs: store.tags(forRelativePath: item.relativePath).map(\.id),
            wasFavorite: store.isFavorite(relativePath: item.relativePath)
        )
        let trashName = UUID().uuidString + "__" + item.name
        let destination = WorkspacePaths.trashURL.appendingPathComponent(trashName)
        try FileManager.default.moveItem(at: item.url, to: destination)
        var index = loadIndex()
        index[trashName] = record
        saveIndex(index)
    }

    static func items() -> [TrashItem] {
        WorkspacePaths.ensureDirectories()
        let index = loadIndex()
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: WorkspacePaths.trashURL, includingPropertiesForKeys: nil, options: []
        )) ?? []
        return urls.compactMap { url in
            guard url.lastPathComponent != "index.json" else { return nil }
            let record = index[url.lastPathComponent] ?? TrashRecord(
                originalRelativePath: url.lastPathComponent,
                name: url.lastPathComponent,
                deletedAt: .distantPast
            )
            let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .fileSizeKey])
            return TrashItem(
                url: url,
                record: record,
                isDirectory: values?.isDirectory == true,
                size: Int64(values?.fileSize ?? 0)
            )
        }
        .sorted { $0.record.deletedAt > $1.record.deletedAt }
    }

    static func restore(_ trashItem: TrashItem) throws {
        let original = WorkspacePaths.workspaceURL
            .appendingPathComponent(trashItem.record.originalRelativePath)
        let parent = original.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
        let destination = FileOps.uniqueURL(in: parent, name: trashItem.record.name)
        try FileManager.default.moveItem(at: trashItem.url, to: destination)
        var index = loadIndex()
        index.removeValue(forKey: trashItem.url.lastPathComponent)
        saveIndex(index)

        let store = WorkbenchStore.shared
        let relativePath = WorkspacePaths.relativePath(for: destination)
        if !trashItem.record.tagIDs.isEmpty {
            store.setTags(trashItem.record.tagIDs, forRelativePath: relativePath)
        }
        if trashItem.record.wasFavorite, !store.isFavorite(relativePath: relativePath) {
            store.toggleFavorite(relativePath: relativePath)
        }
    }

    static func deletePermanently(_ trashItem: TrashItem) throws {
        try FileManager.default.removeItem(at: trashItem.url)
        var index = loadIndex()
        index.removeValue(forKey: trashItem.url.lastPathComponent)
        saveIndex(index)
    }

    static func emptyTrash() throws {
        for item in items() {
            try FileManager.default.removeItem(at: item.url)
        }
        saveIndex([:])
    }
}

// MARK: - 共有シート / 写真ピッカー

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: items, applicationActivities: nil)
        controller.popoverPresentationController?.sourceView = controller.view
        return controller
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

struct PhotoPicker: UIViewControllerRepresentable {
    var onPick: ([(data: Data, name: String)]) -> Void

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var configuration = PHPickerConfiguration(photoLibrary: .shared())
        configuration.filter = .images
        configuration.selectionLimit = 0
        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: PHPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(onPick: onPick)
    }

    @MainActor
    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        private let onPick: ([(data: Data, name: String)]) -> Void
        private var collected: [(data: Data, name: String)] = []
        private var remaining = 0

        init(onPick: @escaping ([(data: Data, name: String)]) -> Void) {
            self.onPick = onPick
        }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            picker.dismiss(animated: true)
            guard !results.isEmpty else {
                onPick([])
                return
            }
            collected = []
            remaining = results.count
            for result in results {
                let provider = result.itemProvider
                let typeIdentifier = provider.registeredTypeIdentifiers.first {
                    UTType($0)?.conforms(to: .image) == true
                } ?? UTType.image.identifier
                let suggestedName = provider.suggestedName ?? "Photo"
                let name: String
                if (suggestedName as NSString).pathExtension.isEmpty,
                   let ext = UTType(typeIdentifier)?.preferredFilenameExtension {
                    name = suggestedName + "." + ext
                } else {
                    name = suggestedName
                }
                provider.loadDataRepresentation(forTypeIdentifier: typeIdentifier) { [weak self] data, _ in
                    Task { @MainActor in
                        self?.finishOne(data: data, name: name)
                    }
                }
            }
        }

        private func finishOne(data: Data?, name: String) {
            if let data {
                collected.append((data, name))
            }
            remaining -= 1
            if remaining <= 0 {
                onPick(collected)
                collected = []
            }
        }
    }
}

// MARK: - 移動先フォルダ選択

struct FolderPickerView: View {
    var excludedRelativePaths: Set<String>
    var onPick: (URL) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var folders: [FileItem] = []

    var body: some View {
        WithPerceptionTracking {
            let settings = WorkbenchSettings.shared
            List {
                Button {
                    onPick(WorkspacePaths.workspaceURL)
                    dismiss()
                } label: {
                    Label("Workspace", systemImage: "folder")
                }
                ForEach(folders) { folder in
                    Button {
                        onPick(folder.url)
                        dismiss()
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "folder")
                                .foregroundStyle(.secondary)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(folder.name)
                                Text(folder.relativePath)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                        .padding(.leading, CGFloat(depth(of: folder)) * 16)
                    }
                    .foregroundStyle(.primary)
                }
            }
            .navigationTitle(settings.text("移動先", "Move to"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(settings.text("キャンセル", "Cancel")) { dismiss() }
                }
            }
            .onAppear {
                folders = FileOps.recursiveItems(
                    under: WorkspacePaths.workspaceURL,
                    showHidden: settings.showHiddenFiles
                )
                .filter { $0.isDirectory && !isExcluded($0.relativePath) }
                .sorted { $0.relativePath.localizedStandardCompare($1.relativePath) == .orderedAscending }
            }
        }
    }

    private func depth(of folder: FileItem) -> Int {
        folder.relativePath.split(separator: "/").count - 1
    }

    private func isExcluded(_ relativePath: String) -> Bool {
        excludedRelativePaths.contains { excluded in
            relativePath == excluded || relativePath.hasPrefix(excluded + "/")
        }
    }
}

// MARK: - タグ選択 / 管理

struct TagPickerView: View {
    @Binding var selectedTagIDs: [String]

    @State private var newTagName = ""
    @State private var newTagColorName = "blue"
    @State private var editingTag: WorkbenchTag?

    init(selectedTagIDs: Binding<[String]>) {
        _selectedTagIDs = selectedTagIDs
    }

    var body: some View {
        WithPerceptionTracking {
            let settings = WorkbenchSettings.shared
            let store = WorkbenchStore.shared
            List {
                if store.tags.isEmpty {
                    Text(settings.text("タグはまだありません。下から追加できます。", "No tags yet. Add one below."))
                        .foregroundStyle(.secondary)
                } else {
                    Section {
                        ForEach(store.tags) { tag in
                            Button {
                                toggle(tag)
                            } label: {
                                HStack(spacing: 10) {
                                    Circle()
                                        .fill(tag.color)
                                        .frame(width: 12, height: 12)
                                    Text(tag.name)
                                        .foregroundStyle(.primary)
                                    Spacer()
                                    if selectedTagIDs.contains(tag.id) {
                                        Image(systemName: "checkmark")
                                            .foregroundStyle(Color.accentColor)
                                    }
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button(role: .destructive) {
                                    delete(tag)
                                } label: {
                                    Label(settings.text("削除", "Delete"), systemImage: "trash")
                                }
                                Button {
                                    editingTag = tag
                                } label: {
                                    Label(settings.text("編集", "Edit"), systemImage: "pencil")
                                }
                                .tint(.orange)
                            }
                            .contextMenu {
                                Button {
                                    editingTag = tag
                                } label: {
                                    Label(settings.text("名前と色を変更", "Rename and recolor"), systemImage: "pencil")
                                }
                                Button(role: .destructive) {
                                    delete(tag)
                                } label: {
                                    Label(settings.text("削除", "Delete"), systemImage: "trash")
                                }
                            }
                        }
                    }
                }

                Section(settings.text("新しいタグ", "New tag")) {
                    TextField(settings.text("タグ名", "Tag name"), text: $newTagName)
                    colorRow(selection: $newTagColorName)
                    Button {
                        addTag()
                    } label: {
                        Label(settings.text("タグを追加", "Add tag"), systemImage: "plus")
                    }
                    .disabled(newTagName.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .navigationTitle(settings.text("タグ", "Tags"))
            .navigationBarTitleDisplayMode(.inline)
            .sheet(item: $editingTag) { tag in
                TagEditView(tag: tag)
            }
        }
    }

    private func colorRow(selection: Binding<String>) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(WorkbenchTag.colorNames, id: \.self) { colorName in
                    Button {
                        selection.wrappedValue = colorName
                    } label: {
                        Circle()
                            .fill(WorkbenchTag(name: "", colorName: colorName).color)
                            .frame(width: 28, height: 28)
                            .overlay {
                                if selection.wrappedValue == colorName {
                                    Image(systemName: "checkmark")
                                        .font(.caption.bold())
                                        .foregroundStyle(.white)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 4)
        }
    }

    private func toggle(_ tag: WorkbenchTag) {
        if let index = selectedTagIDs.firstIndex(of: tag.id) {
            selectedTagIDs.remove(at: index)
        } else {
            selectedTagIDs.append(tag.id)
        }
    }

    private func addTag() {
        let name = newTagName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        let tag = WorkbenchStore.shared.addTag(name: name, colorName: newTagColorName)
        if !selectedTagIDs.contains(tag.id) {
            selectedTagIDs.append(tag.id)
        }
        newTagName = ""
    }

    private func delete(_ tag: WorkbenchTag) {
        selectedTagIDs.removeAll { $0 == tag.id }
        WorkbenchStore.shared.deleteTag(id: tag.id)
    }
}

private struct TagEditView: View {
    let tag: WorkbenchTag

    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var colorName: String

    init(tag: WorkbenchTag) {
        self.tag = tag
        _name = State(initialValue: tag.name)
        _colorName = State(initialValue: tag.colorName)
    }

    var body: some View {
        WithPerceptionTracking {
            let settings = WorkbenchSettings.shared
            NavigationStackCompat {
                Form {
                    Section(settings.text("タグ名", "Tag name")) {
                        TextField(settings.text("タグ名", "Tag name"), text: $name)
                    }
                    Section(settings.text("色", "Color")) {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 44))], spacing: 12) {
                            ForEach(WorkbenchTag.colorNames, id: \.self) { candidate in
                                Button {
                                    colorName = candidate
                                } label: {
                                    Circle()
                                        .fill(WorkbenchTag(name: "", colorName: candidate).color)
                                        .frame(width: 32, height: 32)
                                        .overlay {
                                            if colorName == candidate {
                                                Image(systemName: "checkmark")
                                                    .font(.caption.bold())
                                                    .foregroundStyle(.white)
                                            }
                                        }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
                .navigationTitle(settings.text("タグを編集", "Edit tag"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(settings.text("キャンセル", "Cancel")) { dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(settings.text("保存", "Save")) {
                            let trimmed = name.trimmingCharacters(in: .whitespaces)
                            if !trimmed.isEmpty {
                                WorkbenchStore.shared.renameTag(id: tag.id, name: trimmed, colorName: colorName)
                            }
                            dismiss()
                        }
                    }
                }
            }
        }
    }
}