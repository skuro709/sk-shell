import Perception
import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct SnippetsView: View {
    private let paste: (String) -> Void
    private let canPaste: Bool
    private let close: () -> Void

    init(paste: @escaping (String) -> Void, canPaste: Bool, close: @escaping () -> Void) {
        self.paste = paste
        self.canPaste = canPaste
        self.close = close
    }

    @State private var path: [String] = []
    @State private var searchText = ""
    @State private var filter: SnippetFilter = .all
    @State private var sort: SnippetSort = .updated
    @State private var sheet: SnippetSheet?
    @State private var deleteTarget: Snippet?
    @State private var showImporter = false
    @State private var pendingImport: [Snippet]?
    @State private var message: String?

    var body: some View {
        NavigationStackCompat(path: $path) {
            WithPerceptionTracking {
                content
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        let settings = WorkbenchSettings.shared
        let store = WorkbenchStore.shared
        let visible = visibleSnippets(store: store)
        VStack(spacing: 0) {
            filterChips(settings: settings, store: store)
            if visible.isEmpty {
                ContentUnavailableViewCompat(
                    title: "\(emptyTitle(settings: settings, store: store))",
                    systemImage: "text.badge.plus"
                )
            } else {
                List {
                    ForEach(visible) { snippet in
                        row(snippet: snippet, settings: settings, store: store)
                    }
                }
                .listStyle(.plain)
            }
        }
        .navigationTitle(settings.text("スニペット", "Snippets"))
        .searchable(
            text: $searchText,
            prompt: Text(settings.text("スニペットを検索", "Search snippets"))
        )
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button {
                    close()
                } label: {
                    Image(systemName: "xmark")
                }
                .accessibilityLabel(settings.text("ターミナルへ戻る", "Back to terminal"))
            }
            ToolbarItemGroup(placement: .navigationBarTrailing) {
                createMenu(settings: settings)
                optionsMenu(settings: settings, store: store)
            }
        }
        .navigationDestinationCompat(for: String.self, path: $path) { id in
            SnippetDetailView(snippetID: id, paste: paste, canPaste: canPaste, close: close)
        }
        .sheet(item: $sheet) { sheet in
            sheetContent(sheet, settings: settings, store: store)
        }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.json]) { result in
            handleImport(result)
        }
        .alert(
            Text(settings.text("スニペットを削除しますか？", "Delete this snippet?")),
            isPresented: Binding(
                get: { deleteTarget != nil },
                set: { if !$0 { deleteTarget = nil } }
            )
        ) {
            Button(settings.text("削除", "Delete"), role: .destructive) {
                if let deleteTarget {
                    store.deleteSnippet(id: deleteTarget.id)
                }
                deleteTarget = nil
            }
            Button(settings.text("キャンセル", "Cancel"), role: .cancel) {
                deleteTarget = nil
            }
        } message: {
            Text(deleteTarget?.title ?? "")
        }
        .alert(
            Text(settings.text(
                "同じ名前のスニペットがあります",
                "Some snippets have the same title"
            )),
            isPresented: Binding(
                get: { pendingImport != nil },
                set: { if !$0 { pendingImport = nil } }
            )
        ) {
            Button(settings.text("上書きする", "Overwrite")) {
                applyPendingImport(mode: .overwrite)
            }
            Button(settings.text("名前を変えて追加する", "Add with a new name")) {
                applyPendingImport(mode: .rename)
            }
            Button(settings.text("読み飛ばす", "Skip duplicates")) {
                applyPendingImport(mode: .skip)
            }
            Button(settings.text("キャンセル", "Cancel"), role: .cancel) {
                pendingImport = nil
            }
        } message: {
            Text(settings.text(
                "重複した名前のスニペットをどうするか選んでください。",
                "Choose what to do with snippets whose title already exists."
            ))
        }
        .alert(
            Text(message ?? ""),
            isPresented: Binding(
                get: { message != nil },
                set: { if !$0 { message = nil } }
            )
        ) {
            Button("OK", role: .cancel) { message = nil }
        }
    }

    private func emptyTitle(settings: WorkbenchSettings, store: WorkbenchStore) -> String {
        store.snippets.isEmpty
            ? settings.text("スニペットがありません", "No Snippets")
            : settings.text("見つかりませんでした", "No Results")
    }

    // 絞り込みと並び替え

    private func visibleSnippets(store: WorkbenchStore) -> [Snippet] {
        var result = store.snippets
        switch filter {
        case .all:
            break
        case .recent:
            result = result.filter { $0.lastUsedAt != nil }
        case .favorites:
            result = result.filter { $0.isFavorite }
        case let .language(language):
            result = result.filter { $0.language == language }
        case let .tag(tagID):
            result = result.filter { $0.tagIDs.contains(tagID) }
        }
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !query.isEmpty {
            result = result.filter { snippet in
                let tagNames = snippet.tagIDs.compactMap { store.tag(id: $0)?.name }
                let haystack = [snippet.title, snippet.detail, snippet.body, snippet.language]
                    + tagNames
                return haystack.contains { $0.localizedCaseInsensitiveContains(query) }
            }
        }
        if filter == .recent {
            result.sort {
                ($0.lastUsedAt ?? .distantPast) > ($1.lastUsedAt ?? .distantPast)
            }
        } else {
            switch sort {
            case .updated:
                result.sort { $0.updatedAt > $1.updatedAt }
            case .name:
                result.sort {
                    $0.title.localizedStandardCompare($1.title) == .orderedAscending
                }
            case .useCount:
                result.sort {
                    $0.useCount != $1.useCount
                        ? $0.useCount > $1.useCount
                        : $0.updatedAt > $1.updatedAt
                }
            }
        }
        return result
    }

    private func filterChips(settings: WorkbenchSettings, store: WorkbenchStore) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip(
                    title: settings.text("すべて", "All"),
                    isSelected: filter == .all
                ) { filter = .all }
                chip(
                    title: settings.text("最近", "Recent"),
                    isSelected: filter == .recent
                ) { filter = .recent }
                chip(
                    title: settings.text("お気に入り", "Favorites"),
                    isSelected: filter == .favorites
                ) { filter = .favorites }
                languageMenuChip(settings: settings, store: store)
                tagMenuChip(settings: settings, store: store)
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
        }
    }

    private func languageMenuChip(settings: WorkbenchSettings, store: WorkbenchStore) -> some View {
        let counts = Dictionary(grouping: store.snippets, by: \.language)
            .mapValues(\.count)
        let languages = Snippet.languages.filter { counts[$0] != nil }
            + counts.keys.filter { !Snippet.languages.contains($0) }.sorted()
        let isSelected: Bool
        let title: String
        if case let .language(language) = filter {
            isSelected = true
            title = language
        } else {
            isSelected = false
            title = settings.text("言語", "Language")
        }
        return Menu {
            ForEach(languages, id: \.self) { language in
                Button("\(language) (\(counts[language] ?? 0))") {
                    filter = .language(language)
                }
            }
            if languages.isEmpty {
                Button(settings.text("スニペットがありません", "No snippets")) {}
                    .disabled(true)
            }
        } label: {
            chipLabel(title: title, isSelected: isSelected, showsChevron: true)
        }
    }

    private func tagMenuChip(settings: WorkbenchSettings, store: WorkbenchStore) -> some View {
        let isSelected: Bool
        let title: String
        if case let .tag(tagID) = filter {
            isSelected = true
            title = store.tag(id: tagID)?.name ?? settings.text("タグ", "Tag")
        } else {
            isSelected = false
            title = settings.text("タグ", "Tag")
        }
        return Menu {
            ForEach(store.tags) { tag in
                let count = store.snippets.filter { $0.tagIDs.contains(tag.id) }.count
                Button("\(tag.name) (\(count))") {
                    filter = .tag(tag.id)
                }
            }
            if store.tags.isEmpty {
                Button(settings.text("タグがありません", "No tags")) {}
                    .disabled(true)
            }
        } label: {
            chipLabel(title: title, isSelected: isSelected, showsChevron: true)
        }
    }

    private func chip(
        title: String,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            chipLabel(title: title, isSelected: isSelected, showsChevron: false)
        }
        .buttonStyle(.plain)
    }

    private func chipLabel(title: String, isSelected: Bool, showsChevron: Bool) -> some View {
        HStack(spacing: 4) {
            Text(title)
            if showsChevron {
                Image(systemName: "chevron.down")
                    .font(.caption2.weight(.semibold))
            }
        }
        .font(.subheadline.weight(isSelected ? .semibold : .regular))
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .foregroundStyle(isSelected ? Color.white : Color.primary)
        .background(
            Capsule().fill(isSelected ? Color.accentColor : Color.secondary.opacity(0.15))
        )
    }

    // ツールバーのメニュー

    private func createMenu(settings: WorkbenchSettings) -> some View {
        Menu {
            Button {
                sheet = .editor(.create(body: ""))
            } label: {
                Label(settings.text("新規作成", "New Snippet"), systemImage: "square.and.pencil")
            }
            Button {
                sheet = .editor(.create(body: UIPasteboard.general.string ?? ""))
            } label: {
                Label(
                    settings.text("クリップボードから取り込む", "Import from Clipboard"),
                    systemImage: "doc.on.clipboard"
                )
            }
            Button {
                showImporter = true
            } label: {
                Label(
                    settings.text("JSONを読み込む", "Import JSON"),
                    systemImage: "square.and.arrow.down"
                )
            }
        } label: {
            Image(systemName: "plus")
        }
        .accessibilityLabel(Text(settings.text("スニペットを追加", "Add Snippet")))
    }

    private func optionsMenu(settings: WorkbenchSettings, store: WorkbenchStore) -> some View {
        Menu {
            Section(settings.text("並び替え", "Sort")) {
                sortButton(.updated, title: settings.text("更新順", "Recently Updated"))
                sortButton(.name, title: settings.text("名前順", "Name"))
                sortButton(.useCount, title: settings.text("使用回数順", "Most Used"))
            }
            Section(settings.text("書き出し", "Export")) {
                Button {
                    export(
                        WorkbenchStore.shared.snippets,
                        format: .json,
                        settings: settings,
                        store: store
                    )
                } label: {
                    Label(
                        settings.text("すべてをJSONで書き出す", "Export All as JSON"),
                        systemImage: "curlybraces"
                    )
                }
                .disabled(store.snippets.isEmpty)
                Button {
                    export(
                        WorkbenchStore.shared.snippets,
                        format: .markdown,
                        settings: settings,
                        store: store
                    )
                } label: {
                    Label(
                        settings.text("すべてをMarkdownで書き出す", "Export All as Markdown"),
                        systemImage: "doc.text"
                    )
                }
                .disabled(store.snippets.isEmpty)
            }
        } label: {
            Image(systemName: "ellipsis.circle")
        }
        .accessibilityLabel(Text(settings.text("その他の操作", "More Actions")))
    }

    @ViewBuilder
    private func sortButton(_ value: SnippetSort, title: String) -> some View {
        Button {
            sort = value
        } label: {
            if sort == value {
                Label(title, systemImage: "checkmark")
            } else {
                Text(title)
            }
        }
    }

    // 一覧の行

    private func row(
        snippet: Snippet,
        settings: WorkbenchSettings,
        store: WorkbenchStore
    ) -> some View {
        HStack(spacing: 4) {
            Button {
                path.append(snippet.id)
            } label: {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 4) {
                            Text(snippet.title)
                                .lineLimit(1)
                            if snippet.isFavorite {
                                Image(systemName: "star.fill")
                                    .font(.caption)
                                    .foregroundStyle(.yellow)
                            }
                        }
                        Text(firstLine(of: snippet.body))
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        HStack(spacing: 6) {
                            Text(snippet.language)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            ForEach(snippet.tagIDs, id: \.self) { tagID in
                                if let tag = store.tag(id: tagID) {
                                    Text(tag.name)
                                        .font(.caption2)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 1)
                                        .background(
                                            Capsule().fill(tag.color.opacity(0.2))
                                        )
                                }
                            }
                        }
                    }
                    Spacer()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Menu {
                Button {
                    sheet = .editor(.edit(snippet))
                } label: {
                    Label(settings.text("編集", "Edit"), systemImage: "pencil")
                }
                Button {
                    duplicate(snippet, settings: settings, store: store)
                } label: {
                    Label(settings.text("複製", "Duplicate"), systemImage: "plus.square.on.square")
                }
                Button {
                    toggleFavorite(snippet, store: store)
                } label: {
                    Label(
                        snippet.isFavorite
                            ? settings.text("お気に入りを外す", "Remove from Favorites")
                            : settings.text("お気に入り", "Favorite"),
                        systemImage: snippet.isFavorite ? "star.slash" : "star"
                    )
                }
                Button {
                    sheet = .tags(snippetID: snippet.id)
                } label: {
                    Label(settings.text("タグ付け", "Tags"), systemImage: "tag")
                }
                Button {
                    export([snippet], format: .json, settings: settings, store: store)
                } label: {
                    Label(
                        settings.text("JSONで書き出す", "Export as JSON"),
                        systemImage: "curlybraces"
                    )
                }
                Button {
                    export([snippet], format: .markdown, settings: settings, store: store)
                } label: {
                    Label(
                        settings.text("Markdownで書き出す", "Export as Markdown"),
                        systemImage: "doc.text"
                    )
                }
                Button(role: .destructive) {
                    deleteTarget = snippet
                } label: {
                    Label(settings.text("削除", "Delete"), systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .frame(width: 36, height: 36)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(Text(settings.text("その他の操作", "More Actions")))
        }
        .padding(.vertical, 2)
    }

    private func firstLine(of body: String) -> String {
        body.split(separator: "\n", maxSplits: 1).first.map(String.init) ?? body
    }

    private func duplicate(
        _ snippet: Snippet,
        settings: WorkbenchSettings,
        store: WorkbenchStore
    ) {
        var copy = snippet
        copy.id = UUID().uuidString
        copy.title += settings.text(" のコピー", " copy")
        copy.useCount = 0
        copy.lastUsedAt = nil
        copy.createdAt = Date()
        store.upsertSnippet(copy)
    }

    private func toggleFavorite(_ snippet: Snippet, store: WorkbenchStore) {
        var updated = snippet
        updated.isFavorite.toggle()
        store.upsertSnippet(updated)
    }

    // シート

    @ViewBuilder
    private func sheetContent(
        _ sheet: SnippetSheet,
        settings: WorkbenchSettings,
        store: WorkbenchStore
    ) -> some View {
        switch sheet.kind {
        case let .editor(.create(body)):
            SnippetEditorView(snippet: nil, initialBody: body)
        case let .editor(.edit(snippet)):
            SnippetEditorView(snippet: snippet, initialBody: snippet.body)
        case let .tags(snippetID):
            NavigationStackCompat {
                WithPerceptionTracking {
                    TagPickerView(selectedTagIDs: tagBinding(snippetID: snippetID, store: store))
                        .navigationTitle(settings.text("タグ付け", "Tags"))
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .navigationBarTrailing) {
                                Button(settings.text("完了", "Done")) {
                                    self.sheet = nil
                                }
                            }
                        }
                }
            }
        case let .share(payload):
            SnippetShareSheet(activityItems: payload.urls)
        }
    }

    private func tagBinding(snippetID: String, store: WorkbenchStore) -> Binding<[String]> {
        Binding(
            get: {
                store.snippets.first { $0.id == snippetID }?.tagIDs ?? []
            },
            set: { newTagIDs in
                guard var snippet = store.snippets.first(where: { $0.id == snippetID })
                else { return }
                snippet.tagIDs = newTagIDs
                store.upsertSnippet(snippet)
            }
        )
    }

    // 書き出し

    private func export(
        _ snippets: [Snippet],
        format: SnippetExportFormat,
        settings: WorkbenchSettings,
        store: WorkbenchStore
    ) {
        let data: Data?
        let fileName: String
        let baseName = snippets.count == 1
            ? sanitizedFileName(snippets[0].title)
            : "snippets"
        switch format {
        case .json:
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            data = try? encoder.encode(snippets)
            fileName = baseName + ".json"
        case .markdown:
            data = markdown(for: snippets, settings: settings, store: store)
                .data(using: .utf8)
            fileName = baseName + ".md"
        }
        guard let data else {
            message = settings.text("書き出しに失敗しました。", "Export failed.")
            return
        }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(fileName)
        do {
            try data.write(to: url, options: .atomic)
            sheet = .share(SnippetSharePayload(urls: [url]))
        } catch {
            message = settings.text("書き出しに失敗しました。", "Export failed.")
        }
    }

    private func markdown(
        for snippets: [Snippet],
        settings: WorkbenchSettings,
        store: WorkbenchStore
    ) -> String {
        snippets.map { snippet in
            var lines = ["# \(snippet.title)", ""]
            if !snippet.detail.isEmpty {
                lines += [snippet.detail, ""]
            }
            lines += [
                "```\(snippet.language.lowercased())",
                snippet.body,
                "```",
            ]
            let tagNames = snippet.tagIDs.compactMap { store.tag(id: $0)?.name }
            if !tagNames.isEmpty {
                lines += [
                    "",
                    "\(settings.text("タグ", "Tags")): \(tagNames.joined(separator: ", "))",
                ]
            }
            return lines.joined(separator: "\n")
        }
        .joined(separator: "\n\n---\n\n") + "\n"
    }

    private func sanitizedFileName(_ name: String) -> String {
        let cleaned = name
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? "snippet" : cleaned
    }

    // 読み込み

    private func handleImport(_ result: Result<URL, Error>) {
        let settings = WorkbenchSettings.shared
        guard case let .success(url) = result else { return }
        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed { url.stopAccessingSecurityScopedResource() }
        }
        guard let data = try? Data(contentsOf: url) else {
            message = settings.text("ファイルを読み込めませんでした。", "Could not read the file.")
            return
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let imported = (try? decoder.decode([Snippet].self, from: data))
            ?? (try? decoder.decode(Snippet.self, from: data)).map { [$0] }
        guard let imported, !imported.isEmpty else {
            message = settings.text(
                "スニペットのJSONとして読み込めませんでした。",
                "This file could not be read as snippet JSON."
            )
            return
        }
        let existingTitles = Set(WorkbenchStore.shared.snippets.map(\.title))
        if imported.contains(where: { existingTitles.contains($0.title) }) {
            pendingImport = imported
        } else {
            applyImport(imported, mode: .skip)
        }
    }

    private func applyPendingImport(mode: SnippetImportMode) {
        guard let pendingImport else { return }
        self.pendingImport = nil
        applyImport(pendingImport, mode: mode)
    }

    private func applyImport(_ imported: [Snippet], mode: SnippetImportMode) {
        let settings = WorkbenchSettings.shared
        let store = WorkbenchStore.shared
        var result = store.snippets
        var added = 0
        var replaced = 0
        var skipped = 0
        for var snippet in imported {
            if let index = result.firstIndex(where: { $0.title == snippet.title }) {
                switch mode {
                case .overwrite:
                    snippet.id = result[index].id
                    result[index] = snippet
                    replaced += 1
                case .rename:
                    snippet.title = uniqueTitle(snippet.title, in: result)
                    snippet.id = uniqueID(snippet.id, in: result)
                    result.append(snippet)
                    added += 1
                case .skip:
                    skipped += 1
                }
            } else {
                snippet.id = uniqueID(snippet.id, in: result)
                result.append(snippet)
                added += 1
            }
        }
        store.replaceSnippets(result)
        var parts: [String] = []
        if added > 0 {
            parts.append(settings.text("\(added)件を追加しました", "Added \(added)"))
        }
        if replaced > 0 {
            parts.append(settings.text("\(replaced)件を上書きしました", "Overwrote \(replaced)"))
        }
        if skipped > 0 {
            parts.append(settings.text("\(skipped)件を読み飛ばしました", "Skipped \(skipped)"))
        }
        message = parts.joined(separator: settings.text("、", ", "))
            + settings.text("。", ".")
    }

    private func uniqueTitle(_ title: String, in snippets: [Snippet]) -> String {
        let titles = Set(snippets.map(\.title))
        var candidate = title
        var number = 2
        while titles.contains(candidate) {
            candidate = "\(title) \(number)"
            number += 1
        }
        return candidate
    }

    private func uniqueID(_ id: String, in snippets: [Snippet]) -> String {
        snippets.contains { $0.id == id } ? UUID().uuidString : id
    }
}

private enum SnippetFilter: Hashable {
    case all
    case recent
    case favorites
    case language(String)
    case tag(String)
}

private enum SnippetSort {
    case updated
    case name
    case useCount
}

private enum SnippetImportMode {
    case overwrite
    case rename
    case skip
}

private enum SnippetExportFormat {
    case json
    case markdown
}

private enum SnippetEditorTarget {
    case create(body: String)
    case edit(Snippet)
}

private struct SnippetSharePayload {
    let urls: [URL]
}

private struct SnippetSheet: Identifiable {
    let id = UUID()
    let kind: Kind

    enum Kind {
        case editor(SnippetEditorTarget)
        case tags(snippetID: String)
        case share(SnippetSharePayload)
    }

    static func editor(_ target: SnippetEditorTarget) -> SnippetSheet {
        SnippetSheet(kind: .editor(target))
    }

    static func tags(snippetID: String) -> SnippetSheet {
        SnippetSheet(kind: .tags(snippetID: snippetID))
    }

    static func share(_ payload: SnippetSharePayload) -> SnippetSheet {
        SnippetSheet(kind: .share(payload))
    }
}

// スニペットの詳細。穴埋め入力とプレビュー付き
private struct SnippetDetailView: View {
    let snippetID: String
    let paste: (String) -> Void
    let canPaste: Bool
    let close: () -> Void

    @State private var values: [String: String] = [:]
    @State private var didCopy = false
    @State private var showEditor = false
    @State private var showSavePrompt = false
    @State private var fileName = ""
    @State private var message: String?

    var body: some View {
        WithPerceptionTracking {
            let settings = WorkbenchSettings.shared
            let store = WorkbenchStore.shared
            if let snippet = store.snippets.first(where: { $0.id == snippetID }) {
                content(snippet: snippet, settings: settings, store: store)
            } else {
                ContentUnavailableViewCompat(
                    title: "\(settings.text("スニペットがありません", "No Snippets"))",
                    systemImage: "text.badge.plus"
                )
            }
        }
    }

    @ViewBuilder
    private func content(
        snippet: Snippet,
        settings: WorkbenchSettings,
        store: WorkbenchStore
    ) -> some View {
        let fields = PlaceholderParser.fields(in: snippet.body)
        let rendered = PlaceholderParser.render(snippet.body, values: values)
        Form {
            if !snippet.detail.isEmpty {
                Section {
                    Text(snippet.detail)
                }
            }
            Section {
                HStack(spacing: 6) {
                    Text(snippet.language)
                        .foregroundStyle(.secondary)
                    ForEach(snippet.tagIDs, id: \.self) { tagID in
                        if let tag = store.tag(id: tagID) {
                            Text(tag.name)
                                .font(.caption)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1)
                                .background(Capsule().fill(tag.color.opacity(0.2)))
                        }
                    }
                    Spacer()
                    if snippet.isFavorite {
                        Image(systemName: "star.fill")
                            .foregroundStyle(.yellow)
                    }
                }
            }
            Section(settings.text("本文", "Body")) {
                Text(highlightedBody(snippet.body))
                    .font(.system(.body, design: .monospaced))
                    .textSelection(.enabled)
            }
            if !fields.isEmpty {
                Section(settings.text("穴埋め", "Fill in")) {
                    ForEach(fields) { field in
                        HStack {
                            Text(field.name)
                                .foregroundStyle(.secondary)
                            TextField(
                                field.defaultValue.isEmpty ? field.name : field.defaultValue,
                                text: binding(for: field)
                            )
                            .multilineTextAlignment(.trailing)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                        }
                    }
                }
                Section(settings.text("プレビュー", "Preview")) {
                    Text(rendered)
                        .font(.system(.body, design: .monospaced))
                        .textSelection(.enabled)
                }
            }
            Section {
                Button {
                    UIPasteboard.general.string = rendered
                    store.recordSnippetUse(id: snippet.id)
                    didCopy = true
                } label: {
                    Label(
                        didCopy
                            ? settings.text("コピーしました", "Copied")
                            : settings.text("コピー", "Copy"),
                        systemImage: didCopy ? "checkmark" : "doc.on.doc"
                    )
                }
                Button {
                    store.recordSnippetUse(id: snippet.id)
                    paste(rendered)
                    close()
                } label: {
                    Label(
                        settings.text("ターミナルへ貼る", "Paste into terminal"),
                        systemImage: "terminal"
                    )
                }
                .disabled(!canPaste)
                Button {
                    fileName = defaultFileName(for: snippet)
                    showSavePrompt = true
                } label: {
                    Label(
                        settings.text("ファイルとして保存", "Save as File"),
                        systemImage: "square.and.arrow.down"
                    )
                }
                Button {
                    showEditor = true
                } label: {
                    Label(settings.text("編集", "Edit"), systemImage: "pencil")
                }
            }
        }
        .navigationTitle(snippet.title)
        .navigationBarTitleDisplayMode(.inline)
        .onChangeCompat(of: values) {
            didCopy = false
        }
        .sheet(isPresented: $showEditor) {
            SnippetEditorView(snippet: snippet, initialBody: snippet.body)
        }
        .alert(
            Text(settings.text("ファイルとして保存", "Save as File")),
            isPresented: $showSavePrompt
        ) {
            TextField(settings.text("ファイル名", "File name"), text: $fileName)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
            Button(settings.text("保存", "Save")) {
                saveToFile(snippet: snippet, rendered: rendered, settings: settings, store: store)
            }
            Button(settings.text("キャンセル", "Cancel"), role: .cancel) {}
        } message: {
            Text(settings.text(
                "ワークスペース（/workspace）に保存されます。同じ名前がある場合は番号が付きます。",
                "Saved into the workspace (/workspace). A number is added if the name is taken."
            ))
        }
        .alert(
            Text(message ?? ""),
            isPresented: Binding(
                get: { message != nil },
                set: { if !$0 { message = nil } }
            )
        ) {
            Button("OK", role: .cancel) { message = nil }
        }
    }

    private func binding(for field: PlaceholderField) -> Binding<String> {
        Binding(
            get: { values[field.name] ?? field.defaultValue },
            set: { values[field.name] = $0 }
        )
    }

    // {{名前}} の部分だけ色を付ける
    private func highlightedBody(_ body: String) -> AttributedString {
        guard let regex = try? NSRegularExpression(
            pattern: "\\{\\{\\s*[^}:]+?\\s*(?::[^}]*)?\\}\\}"
        ) else {
            return AttributedString(body)
        }
        var result = AttributedString()
        var lastEnd = body.startIndex
        for match in regex.matches(in: body, range: NSRange(body.startIndex..., in: body)) {
            guard let range = Range(match.range, in: body) else { continue }
            result.append(AttributedString(String(body[lastEnd ..< range.lowerBound])))
            var segment = AttributedString(String(body[range]))
            segment.foregroundColor = .orange
            result.append(segment)
            lastEnd = range.upperBound
        }
        result.append(AttributedString(String(body[lastEnd...])))
        return result
    }

    private func defaultFileName(for snippet: Snippet) -> String {
        let base = snippet.title
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let name = base.isEmpty ? "snippet" : base
        switch snippet.language {
        case "Shell": return name + ".sh"
        case "Python": return name + ".py"
        case "JavaScript": return name + ".js"
        case "SQL": return name + ".sql"
        case "Docker": return "Dockerfile"
        case "Markdown": return name + ".md"
        default: return name + ".txt"
        }
    }

    private func saveToFile(
        snippet: Snippet,
        rendered: String,
        settings: WorkbenchSettings,
        store: WorkbenchStore
    ) {
        var name = fileName
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty {
            name = defaultFileName(for: snippet)
        }
        WorkspacePaths.ensureDirectories()
        let url = uniqueURL(forFileName: name, in: WorkspacePaths.workspaceURL)
        do {
            try rendered.write(to: url, atomically: true, encoding: .utf8)
            store.recordSnippetUse(id: snippet.id)
            message = settings.text(
                "\(url.lastPathComponent) として保存しました。",
                "Saved as \(url.lastPathComponent)."
            )
        } catch {
            message = settings.text("保存に失敗しました。", "Could not save the file.")
        }
    }

    private func uniqueURL(forFileName name: String, in directory: URL) -> URL {
        let candidate = directory.appendingPathComponent(name)
        guard FileManager.default.fileExists(atPath: candidate.path) else {
            return candidate
        }
        let nsName = name as NSString
        let ext = nsName.pathExtension
        let base = ext.isEmpty ? name : nsName.deletingPathExtension
        var number = 2
        while true {
            let nextName = ext.isEmpty ? "\(base) \(number)" : "\(base) \(number).\(ext)"
            let next = directory.appendingPathComponent(nextName)
            if !FileManager.default.fileExists(atPath: next.path) {
                return next
            }
            number += 1
        }
    }
}

// スニペットの作成・編集
private struct SnippetEditorView: View {
    @Environment(\.dismiss) private var dismiss

    private let original: Snippet?

    @State private var title: String
    @State private var bodyText: String
    @State private var detail: String
    @State private var language: String
    @State private var tagIDs: [String]
    @State private var isFavorite: Bool
    @State private var showTagPicker = false
    @State private var showPlaceholderPrompt = false
    @State private var placeholderName = ""

    init(snippet: Snippet?, initialBody: String) {
        original = snippet
        _title = State(initialValue: snippet?.title ?? "")
        _bodyText = State(initialValue: snippet?.body ?? initialBody)
        _detail = State(initialValue: snippet?.detail ?? "")
        _language = State(initialValue: snippet?.language ?? "Shell")
        _tagIDs = State(initialValue: snippet?.tagIDs ?? [])
        _isFavorite = State(initialValue: snippet?.isFavorite ?? false)
    }

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !bodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStackCompat {
            WithPerceptionTracking {
                content
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        let settings = WorkbenchSettings.shared
        let store = WorkbenchStore.shared
        Form {
            Section(settings.text("タイトル", "Title")) {
                TextField(settings.text("タイトル", "Title"), text: $title)
            }
            Section(settings.text("本文", "Body")) {
                TextEditor(text: $bodyText)
                    .font(.system(.body, design: .monospaced))
                    .frame(minHeight: 160)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                Button {
                    placeholderName = ""
                    showPlaceholderPrompt = true
                } label: {
                    Label(
                        settings.text("穴埋めを挿入", "Insert Placeholder"),
                        systemImage: "curlybraces"
                    )
                }
            }
            Section(settings.text("説明", "Description")) {
                TextField(settings.text("説明（任意）", "Description (optional)"), text: $detail)
            }
            Section {
                Picker(settings.text("言語", "Language"), selection: $language) {
                    ForEach(languageOptions, id: \.self) { option in
                        Text(option).tag(option)
                    }
                }
                Button {
                    showTagPicker = true
                } label: {
                    HStack {
                        Text(settings.text("タグ", "Tags"))
                            .foregroundStyle(.primary)
                        Spacer()
                        Text(tagSummary(store: store, settings: settings))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Image(systemName: "chevron.forward")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
                Toggle(settings.text("お気に入り", "Favorite"), isOn: $isFavorite)
            }
        }
        .navigationTitle(
            original == nil
                ? settings.text("新規スニペット", "New Snippet")
                : settings.text("スニペットを編集", "Edit Snippet")
        )
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button(settings.text("キャンセル", "Cancel")) {
                    dismiss()
                }
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                Button(settings.text("保存", "Save")) {
                    save()
                }
                .disabled(!canSave)
            }
        }
        .sheet(isPresented: $showTagPicker) {
            NavigationStackCompat {
                WithPerceptionTracking {
                    TagPickerView(selectedTagIDs: $tagIDs)
                        .navigationTitle(settings.text("タグ付け", "Tags"))
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .navigationBarTrailing) {
                                Button(settings.text("完了", "Done")) {
                                    showTagPicker = false
                                }
                            }
                        }
                }
            }
        }
        .alert(
            Text(settings.text("穴埋めを挿入", "Insert Placeholder")),
            isPresented: $showPlaceholderPrompt
        ) {
            TextField(settings.text("名前", "Name"), text: $placeholderName)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
            Button(settings.text("挿入", "Insert")) {
                insertPlaceholder(settings: settings)
            }
            Button(settings.text("キャンセル", "Cancel"), role: .cancel) {}
        } message: {
            Text(settings.text(
                "{{名前}} の形で本文の末尾に追加されます。初期値は {{名前:初期値}} と書けます。",
                "Appended to the end of the body as {{name}}. You can add a default like {{name:default}}."
            ))
        }
    }

    private var languageOptions: [String] {
        Snippet.languages.contains(language)
            ? Snippet.languages
            : Snippet.languages + [language]
    }

    private func tagSummary(store: WorkbenchStore, settings: WorkbenchSettings) -> String {
        let names = tagIDs.compactMap { store.tag(id: $0)?.name }
        return names.isEmpty
            ? settings.text("未設定", "None")
            : names.joined(separator: ", ")
    }

    private func insertPlaceholder(settings: WorkbenchSettings) {
        let name = placeholderName.trimmingCharacters(in: .whitespacesAndNewlines)
        bodyText += "{{\(name.isEmpty ? settings.text("名前", "name") : name)}}"
        placeholderName = ""
    }

    private func save() {
        var snippet = original ?? Snippet(title: "", body: "")
        snippet.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        snippet.body = bodyText
        snippet.detail = detail
        snippet.language = language
        snippet.tagIDs = tagIDs
        snippet.isFavorite = isFavorite
        WorkbenchStore.shared.upsertSnippet(snippet)
        dismiss()
    }
}

struct SnippetShareSheet: UIViewControllerRepresentable {
    let activityItems: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: activityItems, applicationActivities: nil)
    }

    func updateUIViewController(
        _ uiViewController: UIActivityViewController,
        context: Context
    ) {}
}