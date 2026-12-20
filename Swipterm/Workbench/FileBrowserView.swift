import Perception
import SwiftUI
import UniformTypeIdentifiers

private enum FileRoute: Hashable {
    case folder(String)
    case preview(String)
    case trash
}

struct FileBrowserView: View {
    private let paste: (String) -> Void
    private let canPaste: Bool
    private let runCommand: (String) -> Void
    private let close: () -> Void

    @State private var path: [FileRoute] = []
    @State private var sortOrder: FileSortOrder = .name
    @State private var isGrid = false

    init(
        paste: @escaping (String) -> Void,
        canPaste: Bool,
        runCommand: @escaping (String) -> Void,
        close: @escaping () -> Void
    ) {
        self.paste = paste
        self.canPaste = canPaste
        self.runCommand = runCommand
        self.close = close
    }

    var body: some View {
        NavigationStackCompat(path: $path) {
            FolderScreenView(
                relativePath: "",
                path: $path,
                paste: paste,
                canPaste: canPaste,
                runCommand: runCommand,
                close: close,
                sortOrder: $sortOrder,
                isGrid: $isGrid
            )
            .navigationDestinationCompat(for: FileRoute.self, path: $path) { route in
                destination(route)
            }
        }
    }

    @ViewBuilder
    private func destination(_ route: FileRoute) -> some View {
        switch route {
        case let .folder(relativePath):
            FolderScreenView(
                relativePath: relativePath,
                path: $path,
                paste: paste,
                canPaste: canPaste,
                runCommand: runCommand,
                close: close,
                sortOrder: $sortOrder,
                isGrid: $isGrid
            )
        case let .preview(relativePath):
            FilePreviewView(relativePath: relativePath, paste: paste, canPaste: canPaste)
        case .trash:
            TrashView()
        }
    }
}

// MARK: - フォルダ画面

private enum FileFilter: Equatable {
    case all
    case recent
    case favorites
    case language(String)
    case tag(String)
}

private struct FolderScreenView: View {
    let relativePath: String
    @Binding var path: [FileRoute]
    let paste: (String) -> Void
    let canPaste: Bool
    let runCommand: (String) -> Void
    let close: () -> Void
    @Binding var sortOrder: FileSortOrder
    @Binding var isGrid: Bool

    @State private var filter: FileFilter = .all
    @State private var searchText = ""
    @State private var searchWholeWorkspace = false
    @State private var items: [FileItem] = []
    @State private var cachedAllItems: [FileItem]?
    @State private var languageCounts: [(language: String, count: Int)] = []
    @State private var isSelecting = false
    @State private var selected: Set<String> = []
    @State private var alert: BrowserAlert?
    @State private var nameInput = ""
    @State private var sheet: BrowserSheet?
    @State private var deleteTargets: [FileItem]?
    @State private var unzipTarget: FileItem?
    @State private var showFileImporter = false

    private enum NamePrompt {
        case newFolder
        case newFile
        case rename(FileItem)
        case template(FileTemplate)
    }

    private enum BrowserAlert {
        case name(NamePrompt)
        case error(String)
    }

    private enum BrowserSheet: Identifiable {
        case tags(FileItem)
        case move([FileItem])
        case share([URL])
        case photo
        case tagManager

        var id: String {
            switch self {
            case let .tags(item): return "tags:" + item.relativePath
            case let .move(items): return "move:" + items.map(\.relativePath).joined(separator: ",")
            case let .share(urls): return "share:" + urls.map(\.path).joined(separator: ",")
            case .photo: return "photo"
            case .tagManager: return "tagManager"
            }
        }
    }

    private var directoryURL: URL {
        relativePath.isEmpty
            ? WorkspacePaths.workspaceURL
            : WorkspacePaths.workspaceURL.appendingPathComponent(relativePath)
    }

    private var isSearching: Bool {
        !searchText.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        WithPerceptionTracking {
            let settings = WorkbenchSettings.shared
            VStack(spacing: 0) {
                if !relativePath.isEmpty {
                    breadcrumbBar(settings)
                    Divider()
                }
                chipsBar(settings)
                if isSearching {
                    scopePicker(settings)
                }
                Divider()
                content(settings)
            }
            .navigationTitle(
                relativePath.isEmpty
                    ? settings.text("ファイル", "Files")
                    : (relativePath as NSString).lastPathComponent
            )
            .navigationBarTitleDisplayMode(.inline)
            .searchable(
                text: $searchText,
                prompt: Text(settings.text("名前・タグ・言語・内容で検索", "Search name, tag, language, content"))
            )
            .toolbar { toolbarContent(settings) }
            .safeAreaInset(edge: .bottom) {
                if isSelecting {
                    selectionBar(settings)
                }
            }
            .alert(Text(alertTitle(settings)), isPresented: alertBinding) {
                alertActions(settings)
            } message: {
                Text(alertMessage)
            }
            .confirmationDialog(
                Text(deleteTitle(settings)),
                isPresented: deleteBinding,
                titleVisibility: .visible
            ) {
                Button(settings.text("ゴミ箱へ移動", "Move to trash"), role: .destructive) {
                    performDelete()
                }
                Button(settings.text("キャンセル", "Cancel"), role: .cancel) {}
            } message: {
                Text(deleteMessage(settings))
            }
            .sheet(item: $sheet) { sheet in
                sheetContent(sheet, settings)
            }
            .background {
                Color.clear
                    .confirmationDialog(
                        Text(settings.text("解凍しますか？", "Extract archive?")),
                        isPresented: unzipBinding,
                        titleVisibility: .visible
                    ) {
                        Button(settings.text("解凍する", "Extract")) {
                            performUnzip()
                        }
                        Button(settings.text("キャンセル", "Cancel"), role: .cancel) {}
                    } message: {
                        Text(unzipMessage(settings))
                    }
                    .fileImporter(
                        isPresented: $showFileImporter,
                        allowedContentTypes: [.item],
                        allowsMultipleSelection: true
                    ) { result in
                        handleImport(result)
                    }
            }
            .onAppear {
                WorkspacePaths.ensureDirectories()
                WorkbenchStore.shared.pruneMissingFiles()
                refresh(clearCache: true)
            }
            .onChangeCompat(of: searchText) { _ in
                refresh(clearCache: false)
            }
            .onChangeCompat(of: searchWholeWorkspace) { _ in
                refresh(clearCache: false)
            }
            .onChangeCompat(of: sortOrder) { _ in
                refresh(clearCache: false)
            }
            .onChangeCompat(of: settings.showHiddenFiles) { _ in
                refresh(clearCache: true)
            }
        }
    }

    // MARK: - 上部バー

    private func breadcrumbBar(_ settings: WorkbenchSettings) -> some View {
        let components = relativePath.split(separator: "/").map(String.init)
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                Button("Workspace") {
                    jumpToFolder("")
                }
                ForEach(Array(components.enumerated()), id: \.offset) { index, component in
                    Image(systemName: "chevron.right")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                    Button(component) {
                        jumpToFolder(components.prefix(index + 1).joined(separator: "/"))
                    }
                    .font(.subheadline.weight(index == components.count - 1 ? .semibold : .regular))
                }
            }
            .font(.subheadline)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
    }

    private func jumpToFolder(_ target: String) {
        filter = .all
        searchText = ""
        if target.isEmpty {
            path = []
        } else {
            let components = target.split(separator: "/").map(String.init)
            path = components.indices.map { index in
                .folder(components.prefix(index + 1).joined(separator: "/"))
            }
        }
    }

    private func chipsBar(_ settings: WorkbenchSettings) -> some View {
        let store = WorkbenchStore.shared
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip(settings.text("すべて", "All"), selected: filter == .all) {
                    setFilter(.all)
                }
                chip(settings.text("最近", "Recent"), selected: filter == .recent) {
                    setFilter(.recent)
                }
                chip(settings.text("お気に入り", "Favorites"), selected: filter == .favorites) {
                    setFilter(.favorites)
                }
                Menu {
                    if languageCounts.isEmpty {
                        Text(settings.text("言語が見つかりません", "No languages found"))
                    }
                    ForEach(languageCounts, id: \.language) { entry in
                        Button {
                            setFilter(.language(entry.language))
                        } label: {
                            if filter == .language(entry.language) {
                                Label("\(entry.language) (\(entry.count))", systemImage: "checkmark")
                            } else {
                                Text("\(entry.language) (\(entry.count))")
                            }
                        }
                    }
                } label: {
                    chipLabel(languageChipTitle(settings), selected: isLanguageFilter, showsChevron: true)
                }
                .buttonStyle(.plain)
                Menu {
                    if store.tags.isEmpty {
                        Text(settings.text("タグがありません", "No tags"))
                    }
                    ForEach(store.tags) { tag in
                        Button {
                            setFilter(.tag(tag.id))
                        } label: {
                            if filter == .tag(tag.id) {
                                Label("\(tag.name) (\(tagCount(tag)))", systemImage: "checkmark")
                            } else {
                                Label("\(tag.name) (\(tagCount(tag)))", systemImage: "circle.fill")
                            }
                        }
                    }
                } label: {
                    chipLabel(tagChipTitle(settings), selected: isTagFilter, showsChevron: true)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
    }

    private var isLanguageFilter: Bool {
        if case .language = filter { return true }
        return false
    }

    private var isTagFilter: Bool {
        if case .tag = filter { return true }
        return false
    }

    private func languageChipTitle(_ settings: WorkbenchSettings) -> String {
        if case let .language(language) = filter { return language }
        return settings.text("言語", "Language")
    }

    private func tagChipTitle(_ settings: WorkbenchSettings) -> String {
        if case let .tag(id) = filter,
           let tag = WorkbenchStore.shared.tag(id: id) {
            return tag.name
        }
        return settings.text("タグ", "Tags")
    }

    private func tagCount(_ tag: WorkbenchTag) -> Int {
        WorkbenchStore.shared.fileTagIDs.values.filter { $0.contains(tag.id) }.count
    }

    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            chipLabel(title, selected: selected, showsChevron: false)
        }
        .buttonStyle(.plain)
    }

    private func chipLabel(_ title: String, selected: Bool, showsChevron: Bool) -> some View {
        HStack(spacing: 4) {
            Text(title)
                .font(.subheadline)
            if showsChevron {
                Image(systemName: "chevron.down")
                    .font(.caption2)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(selected ? Color.accentColor : Color(.secondarySystemGroupedBackground))
        .foregroundStyle(selected ? Color.white : Color.primary)
        .clipShape(Capsule())
    }

    private func scopePicker(_ settings: WorkbenchSettings) -> some View {
        Picker("", selection: $searchWholeWorkspace) {
            Text(settings.text("このフォルダ", "This folder")).tag(false)
            Text(settings.text("全体", "Workspace")).tag(true)
        }
        .pickerStyle(.segmented)
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
    }

    // MARK: - 一覧

    @ViewBuilder
    private func content(_ settings: WorkbenchSettings) -> some View {
        if items.isEmpty {
            emptyView(settings)
        } else if isGrid {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 88), spacing: 12)], spacing: 16) {
                    ForEach(items) { item in
                        gridCell(item, settings)
                    }
                }
                .padding(12)
            }
            .refreshable { refresh(clearCache: true) }
        } else {
            List {
                ForEach(items) { item in
                    listRow(item, settings)
                }
            }
            .listStyle(.plain)
            .refreshable { refresh(clearCache: true) }
        }
    }

    private func emptyView(_ settings: WorkbenchSettings) -> some View {
        VStack(spacing: 12) {
            Image(systemName: isSearching ? "magnifyingglass" : "folder")
                .font(.system(size: 44))
                .foregroundStyle(.secondary)
            Text(emptyTitle(settings))
                .font(.headline)
            Text(emptyHint(settings))
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func emptyTitle(_ settings: WorkbenchSettings) -> String {
        if isSearching {
            return settings.text("見つかりませんでした", "No results")
        }
        switch filter {
        case .all:
            return settings.text("このフォルダは空です", "This folder is empty")
        case .recent:
            return settings.text("最近のファイルはありません", "No recent files")
        case .favorites:
            return settings.text("お気に入りはありません", "No favorites")
        case .language, .tag:
            return settings.text("該当するファイルはありません", "No matching files")
        }
    }

    private func emptyHint(_ settings: WorkbenchSettings) -> String {
        if filter == .all, !isSearching {
            return settings.text(
                "右上の＋からファイルやフォルダを作成、または取り込めます。",
                "Use the + button to create or import files and folders."
            )
        }
        return ""
    }

    private func listRow(_ item: FileItem, _ settings: WorkbenchSettings) -> some View {
        HStack(spacing: 12) {
            Button {
                tap(item)
            } label: {
                HStack(spacing: 12) {
                    if isSelecting {
                        selectionMark(item)
                    }
                    Image(systemName: item.symbolName)
                        .font(.title3)
                        .foregroundStyle(item.isDirectory ? Color.accentColor : Color.secondary)
                        .frame(width: 28)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(item.name)
                                .lineLimit(1)
                            if WorkbenchStore.shared.isFavorite(relativePath: item.relativePath) {
                                Image(systemName: "star.fill")
                                    .font(.caption2)
                                    .foregroundStyle(.yellow)
                            }
                        }
                        Text(subtitle(item, settings))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        if let excerpt = item.excerpt {
                            Text(excerpt)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }
                        tagDots(item)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if !isSelecting {
                Menu {
                    itemMenu(item, settings)
                } label: {
                    Image(systemName: "ellipsis")
                        .foregroundStyle(.secondary)
                        .frame(width: 32, height: 32)
                        .contentShape(Rectangle())
                }
                if item.isDirectory {
                    Image(systemName: "chevron.forward")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .contextMenu {
            if !isSelecting {
                itemMenu(item, settings)
            }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if !isSelecting {
                Button(role: .destructive) {
                    deleteTargets = [item]
                } label: {
                    Label(settings.text("削除", "Delete"), systemImage: "trash")
                }
                Button {
                    nameInput = item.name
                    alert = .name(.rename(item))
                } label: {
                    Label(settings.text("名前を変更", "Rename"), systemImage: "pencil")
                }
                .tint(.orange)
            }
        }
        .swipeActions(edge: .leading, allowsFullSwipe: false) {
            if !isSelecting {
                Button {
                    WorkbenchStore.shared.toggleFavorite(relativePath: item.relativePath)
                    refresh(clearCache: false)
                } label: {
                    Label(settings.text("お気に入り", "Favorite"), systemImage: "star")
                }
                .tint(.yellow)
            }
        }
    }

    private func gridCell(_ item: FileItem, _ settings: WorkbenchSettings) -> some View {
        Button {
            tap(item)
        } label: {
            VStack(spacing: 6) {
                Image(systemName: item.symbolName)
                    .font(.system(size: 36))
                    .foregroundStyle(item.isDirectory ? Color.accentColor : Color.secondary)
                    .frame(height: 44)
                Text(item.name)
                    .font(.caption)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.primary)
                Text(subtitle(item, settings))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                tagDots(item)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .overlay(alignment: .topLeading) {
            if isSelecting {
                selectionMark(item)
            }
        }
        .overlay(alignment: .topTrailing) {
            if !isSelecting {
                Menu {
                    itemMenu(item, settings)
                } label: {
                    Image(systemName: "ellipsis.circle.fill")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .contextMenu {
            if !isSelecting {
                itemMenu(item, settings)
            }
        }
    }

    private func selectionMark(_ item: FileItem) -> some View {
        Image(systemName: selected.contains(item.relativePath) ? "checkmark.circle.fill" : "circle")
            .font(.title3)
            .foregroundStyle(selected.contains(item.relativePath) ? Color.accentColor : Color.secondary)
    }

    @ViewBuilder
    private func tagDots(_ item: FileItem) -> some View {
        let tags = WorkbenchStore.shared.tags(forRelativePath: item.relativePath)
        if !tags.isEmpty {
            HStack(spacing: 4) {
                ForEach(tags) { tag in
                    Circle()
                        .fill(tag.color)
                        .frame(width: 8, height: 8)
                }
            }
        }
    }

    private func subtitle(_ item: FileItem, _ settings: WorkbenchSettings) -> String {
        if isSearching || filter != .all {
            let parent = (item.relativePath as NSString).deletingLastPathComponent
            return parent.isEmpty ? "Workspace" : parent
        }
        if item.isDirectory {
            let count = item.childCount ?? 0
            return settings.text("\(count) 項目", "\(count) items")
        }
        var parts = [FileOps.formatSize(item.size), FileOps.formatDate(item.modified)]
        if let language = item.language {
            parts.append(language)
        }
        return parts.joined(separator: " • ")
    }

    private func tap(_ item: FileItem) {
        if isSelecting {
            if selected.contains(item.relativePath) {
                selected.remove(item.relativePath)
            } else {
                selected.insert(item.relativePath)
            }
            return
        }
        if item.isDirectory {
            filter = .all
            searchText = ""
            path.append(.folder(item.relativePath))
        } else if item.isArchive {
            unzipTarget = item
        } else {
            path.append(.preview(item.relativePath))
        }
    }

    // MARK: - 項目メニュー

    @ViewBuilder
    private func itemMenu(_ item: FileItem, _ settings: WorkbenchSettings) -> some View {
        let store = WorkbenchStore.shared
        if item.isDirectory {
            Button {
                tap(item)
            } label: {
                Label(settings.text("開く", "Open"), systemImage: "folder")
            }
            Button {
                runCommand("cd " + WorkspacePaths.shellQuoted(WorkspacePaths.guestPath(for: item.url)) + "\n")
                close()
            } label: {
                Label(settings.text("ターミナルで開く", "Open in terminal"), systemImage: "terminal")
            }
            Divider()
        }
        if item.isArchive {
            Button {
                unzipTarget = item
            } label: {
                Label(settings.text("解凍", "Extract"), systemImage: "archivebox")
            }
            Divider()
        }
        Button {
            nameInput = item.name
            alert = .name(.rename(item))
        } label: {
            Label(settings.text("名前を変更", "Rename"), systemImage: "pencil")
        }
        Button {
            sheet = .tags(item)
        } label: {
            Label(settings.text("タグ", "Tags"), systemImage: "tag")
        }
        Button {
            store.toggleFavorite(relativePath: item.relativePath)
            refresh(clearCache: false)
        } label: {
            Label(
                store.isFavorite(relativePath: item.relativePath)
                    ? settings.text("お気に入りから外す", "Remove from favorites")
                    : settings.text("お気に入りに追加", "Add to favorites"),
                systemImage: store.isFavorite(relativePath: item.relativePath) ? "star.fill" : "star"
            )
        }
        Button {
            perform { try FileOps.duplicate(item) }
        } label: {
            Label(settings.text("複製", "Duplicate"), systemImage: "plus.square.on.square")
        }
        Button {
            sheet = .move([item])
        } label: {
            Label(settings.text("移動", "Move"), systemImage: "arrowshape.turn.up.right")
        }
        Button {
            perform { _ = try FileOps.compress([item], into: item.url.deletingLastPathComponent()) }
        } label: {
            Label(settings.text("ZIPに圧縮", "Compress to ZIP"), systemImage: "archivebox")
        }
        Divider()
        Button {
            sheet = .share([item.url])
        } label: {
            Label(settings.text("共有", "Share"), systemImage: "square.and.arrow.up")
        }
        Button {
            UIPasteboard.general.string = WorkspacePaths.guestPath(for: item.url)
        } label: {
            Label(settings.text("パスをコピー", "Copy path"), systemImage: "link")
        }
        Button {
            paste(WorkspacePaths.shellQuoted(WorkspacePaths.guestPath(for: item.url)))
        } label: {
            Label(settings.text("パスをターミナルへ貼る", "Paste path to terminal"), systemImage: "terminal")
        }
        .disabled(!canPaste)
        Divider()
        Button(role: .destructive) {
            deleteTargets = [item]
        } label: {
            Label(settings.text("ゴミ箱へ移動", "Move to trash"), systemImage: "trash")
        }
    }

    // MARK: - ツールバー

    @ToolbarContentBuilder
    private func toolbarContent(_ settings: WorkbenchSettings) -> some ToolbarContent {
        ToolbarItemGroup(placement: .navigationBarTrailing) {
            if isSelecting {
                Button(settings.text("完了", "Done")) {
                    endSelecting()
                }
            } else {
                Menu {
                    addMenu(settings)
                } label: {
                    Image(systemName: "plus")
                }
                Menu {
                    topMenu(settings)
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
    }

    @ViewBuilder
    private func addMenu(_ settings: WorkbenchSettings) -> some View {
        Button {
            nameInput = settings.text("新しいフォルダ", "New Folder")
            alert = .name(.newFolder)
        } label: {
            Label(settings.text("新規フォルダ", "New folder"), systemImage: "folder.badge.plus")
        }
        Button {
            nameInput = "untitled.txt"
            alert = .name(.newFile)
        } label: {
            Label(settings.text("新規ファイル", "New file"), systemImage: "doc.badge.plus")
        }
        Menu {
            ForEach(FileTemplate.all) { template in
                Button(settings.isJapanese ? template.labelJA : template.labelEN) {
                    nameInput = template.defaultName
                    alert = .name(.template(template))
                }
            }
        } label: {
            Label(settings.text("テンプレート", "Templates"), systemImage: "doc.on.doc")
        }
        Divider()
        Button {
            showFileImporter = true
        } label: {
            Label(settings.text("ファイルを取り込む", "Import files"), systemImage: "square.and.arrow.down")
        }
        Button {
            sheet = .photo
        } label: {
            Label(settings.text("写真を取り込む", "Import photos"), systemImage: "photo.on.rectangle")
        }
    }

    @ViewBuilder
    private func topMenu(_ settings: WorkbenchSettings) -> some View {
        Button {
            isSelecting = true
            selected = []
        } label: {
            Label(settings.text("選択", "Select"), systemImage: "checkmark.circle")
        }
        Divider()
        Menu {
            ForEach(FileSortOrder.allCases, id: \.self) { order in
                Button {
                    sortOrder = order
                } label: {
                    if sortOrder == order {
                        Label(order.label(settings), systemImage: "checkmark")
                    } else {
                        Text(order.label(settings))
                    }
                }
            }
        } label: {
            Label(settings.text("並び替え", "Sort"), systemImage: "arrow.up.arrow.down")
        }
        Button {
            isGrid = false
        } label: {
            Label(settings.text("リスト表示", "List view"), systemImage: isGrid ? "list.bullet" : "checkmark")
        }
        Button {
            isGrid = true
        } label: {
            Label(settings.text("グリッド表示", "Grid view"), systemImage: isGrid ? "checkmark" : "square.grid.2x2")
        }
        Divider()
        Button {
            settings.showHiddenFiles.toggle()
        } label: {
            Label(
                settings.text("隠しファイルを表示", "Show hidden files"),
                systemImage: settings.showHiddenFiles ? "checkmark" : "eye.slash"
            )
        }
        Button {
            path.append(.trash)
        } label: {
            Label(settings.text("ゴミ箱", "Trash"), systemImage: "trash")
        }
        Button {
            sheet = .tagManager
        } label: {
            Label(settings.text("タグ管理", "Manage tags"), systemImage: "tag")
        }
    }

    private func selectionBar(_ settings: WorkbenchSettings) -> some View {
        VStack(spacing: 0) {
            Divider()
            HStack(spacing: 20) {
                Text(settings.text("\(selected.count) 件選択中", "\(selected.count) selected"))
                    .font(.subheadline)
                Spacer()
                Button {
                    sheet = .share(selectedItems.map(\.url))
                } label: {
                    Label(settings.text("共有", "Share"), systemImage: "square.and.arrow.up")
                }
                .disabled(selected.isEmpty)
                Button {
                    let targets = selectedItems
                    perform { _ = try FileOps.compress(targets, into: directoryURL) }
                    endSelecting()
                } label: {
                    Label("ZIP", systemImage: "archivebox")
                }
                .disabled(selected.isEmpty)
                Button(role: .destructive) {
                    deleteTargets = selectedItems
                } label: {
                    Label(settings.text("削除", "Delete"), systemImage: "trash")
                }
                .disabled(selected.isEmpty)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Color(.secondarySystemGroupedBackground))
        }
    }

    private var selectedItems: [FileItem] {
        items.filter { selected.contains($0.relativePath) }
    }

    private func endSelecting() {
        isSelecting = false
        selected = []
    }

    // MARK: - アラート / ダイアログ / シート

    private var alertBinding: Binding<Bool> {
        Binding {
            alert != nil
        } set: { presented in
            if !presented { alert = nil }
        }
    }

    private func alertTitle(_ settings: WorkbenchSettings) -> String {
        switch alert {
        case let .name(prompt):
            switch prompt {
            case .newFolder: return settings.text("新規フォルダ", "New folder")
            case .newFile: return settings.text("新規ファイル", "New file")
            case .rename: return settings.text("名前を変更", "Rename")
            case let .template(template):
                return settings.text("テンプレート", "Template") + ": "
                    + (settings.isJapanese ? template.labelJA : template.labelEN)
            }
        case .error:
            return settings.text("エラー", "Error")
        case nil:
            return ""
        }
    }

    private var alertMessage: String {
        if case let .error(message) = alert {
            return message
        }
        return ""
    }

    @ViewBuilder
    private func alertActions(_ settings: WorkbenchSettings) -> some View {
        switch alert {
        case let .name(prompt):
            TextField(settings.text("名前", "Name"), text: $nameInput)
                .autocorrectionDisabled()
            Button(settings.text("キャンセル", "Cancel"), role: .cancel) {}
            Button(settings.text("作成", "Create")) {
                performNamePrompt(prompt, settings)
            }
        case .error, nil:
            Button("OK", role: .cancel) {}
        }
    }

    private var deleteBinding: Binding<Bool> {
        Binding {
            deleteTargets != nil
        } set: { presented in
            if !presented { deleteTargets = nil }
        }
    }

    private func deleteTitle(_ settings: WorkbenchSettings) -> String {
        settings.text("ゴミ箱へ移動しますか？", "Move to trash?")
    }

    private func deleteMessage(_ settings: WorkbenchSettings) -> String {
        guard let deleteTargets else { return "" }
        if deleteTargets.count == 1 {
            return deleteTargets[0].name
        }
        return settings.text("\(deleteTargets.count) 件の項目", "\(deleteTargets.count) items")
    }

    private var unzipBinding: Binding<Bool> {
        Binding {
            unzipTarget != nil
        } set: { presented in
            if !presented { unzipTarget = nil }
        }
    }

    private func unzipMessage(_ settings: WorkbenchSettings) -> String {
        guard let unzipTarget else { return "" }
        return settings.text(
            "\(unzipTarget.name) を同じ場所に解凍します。",
            "Extract \(unzipTarget.name) beside the archive."
        )
    }

    @ViewBuilder
    private func sheetContent(_ sheet: BrowserSheet, _ settings: WorkbenchSettings) -> some View {
        switch sheet {
        case let .tags(item):
            NavigationStackCompat {
                TagPickerView(selectedTagIDs: Binding {
                    WorkbenchStore.shared.tags(forRelativePath: item.relativePath).map(\.id)
                } set: { tagIDs in
                    WorkbenchStore.shared.setTags(tagIDs, forRelativePath: item.relativePath)
                })
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(settings.text("完了", "Done")) {
                            self.sheet = nil
                            refresh(clearCache: false)
                        }
                    }
                }
            }
        case let .move(targets):
            NavigationStackCompat {
                FolderPickerView(
                    excludedRelativePaths: Set(targets.filter(\.isDirectory).map(\.relativePath))
                ) { destination in
                    perform {
                        for target in targets {
                            try FileOps.move(target, to: destination)
                        }
                    }
                }
            }
        case let .share(urls):
            ShareSheet(items: urls)
        case .photo:
            PhotoPicker { photos in
                self.sheet = nil
                guard !photos.isEmpty else { return }
                perform {
                    for photo in photos {
                        try FileOps.saveImportedData(photo.data, name: photo.name, into: directoryURL)
                    }
                }
            }
            .ignoresSafeArea()
        case .tagManager:
            NavigationStackCompat {
                TagPickerView(selectedTagIDs: .constant([]))
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button(settings.text("完了", "Done")) {
                                self.sheet = nil
                                refresh(clearCache: false)
                            }
                        }
                    }
            }
        }
    }

    // MARK: - 操作

    private func perform(_ action: () throws -> Void) {
        do {
            try action()
            refresh(clearCache: true)
        } catch {
            alert = .error(error.localizedDescription)
        }
    }

    private func performNamePrompt(_ prompt: NamePrompt, _ settings: WorkbenchSettings) {
        let name = nameInput.trimmingCharacters(in: .whitespaces)
        guard FileOps.isValidName(name) else {
            alert = .error(settings.text("その名前は使えません。", "That name cannot be used."))
            return
        }
        switch prompt {
        case .newFolder:
            perform {
                try checkNotExists(name, settings)
                try FileOps.createFolder(in: directoryURL, name: name)
            }
        case .newFile:
            perform {
                try checkNotExists(name, settings)
                try FileOps.createFile(in: directoryURL, name: name, content: "")
            }
        case let .template(template):
            perform {
                try checkNotExists(name, settings)
                try FileOps.createFile(in: directoryURL, name: name, content: template.content)
            }
        case let .rename(item):
            guard name != item.name else { return }
            perform {
                try checkNotExists(name, settings, in: item.url.deletingLastPathComponent())
                try FileOps.rename(item, to: name)
            }
        }
    }

    private func checkNotExists(_ name: String, _ settings: WorkbenchSettings, in directory: URL? = nil) throws {
        let target = (directory ?? directoryURL).appendingPathComponent(name)
        if FileManager.default.fileExists(atPath: target.path) {
            throw NSError(
                domain: "sk-shell",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: settings.text(
                    "同名の項目が既にあります。", "An item with that name already exists."
                )]
            )
        }
    }

    private func performDelete() {
        guard let targets = deleteTargets else { return }
        deleteTargets = nil
        perform {
            for target in targets {
                try TrashOps.moveToTrash(target)
            }
        }
        endSelecting()
    }

    private func performUnzip() {
        guard let target = unzipTarget else { return }
        unzipTarget = nil
        do {
            let destination = try FileOps.unzip(target)
            refresh(clearCache: true)
            path.append(.folder(WorkspacePaths.relativePath(for: destination)))
        } catch {
            alert = .error(error.localizedDescription)
        }
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        switch result {
        case let .success(urls):
            perform { try FileOps.importFiles(urls, into: directoryURL) }
        case let .failure(error):
            if (error as NSError).code != NSUserCancelledError {
                alert = .error(error.localizedDescription)
            }
        }
    }

    private func setFilter(_ newFilter: FileFilter) {
        filter = filter == newFilter && newFilter != .all ? .all : newFilter
        refresh(clearCache: false)
    }

    // MARK: - 一覧の再計算

    private func allItems() -> [FileItem] {
        if let cachedAllItems {
            return cachedAllItems
        }
        let scanned = FileOps.recursiveItems(
            under: WorkspacePaths.workspaceURL,
            showHidden: WorkbenchSettings.shared.showHiddenFiles
        )
        cachedAllItems = scanned
        return scanned
    }

    private func refresh(clearCache: Bool) {
        if clearCache {
            cachedAllItems = nil
        }
        let settings = WorkbenchSettings.shared
        let store = WorkbenchStore.shared
        let all = allItems()

        var counts: [String: Int] = [:]
        for item in all where !item.isDirectory {
            if let language = item.language {
                counts[language, default: 0] += 1
            }
        }
        languageCounts = counts
            .map { (language: $0.key, count: $0.value) }
            .sorted {
                $0.count != $1.count ? $0.count > $1.count : $0.language < $1.language
            }

        if isSearching {
            items = searchResults(all: all, settings: settings, store: store)
            return
        }

        switch filter {
        case .all:
            items = FileOps.sorted(
                FileOps.contents(of: directoryURL, showHidden: settings.showHiddenFiles),
                by: sortOrder
            )
        case .recent:
            items = Array(
                all.filter { !$0.isDirectory }
                    .sorted { $0.modified > $1.modified }
                    .prefix(100)
            )
        case .favorites:
            items = FileOps.sorted(
                all.filter { store.favoritePaths.contains($0.relativePath) },
                by: sortOrder
            )
        case let .language(language):
            items = FileOps.sorted(
                all.filter { !$0.isDirectory && $0.language == language },
                by: sortOrder
            )
        case let .tag(id):
            items = FileOps.sorted(
                all.filter { store.fileTagIDs[$0.relativePath]?.contains(id) == true },
                by: sortOrder
            )
        }
    }

    private func searchResults(
        all: [FileItem],
        settings: WorkbenchSettings,
        store: WorkbenchStore
    ) -> [FileItem] {
        let query = searchText.trimmingCharacters(in: .whitespaces)
        let base: [FileItem]
        if searchWholeWorkspace {
            base = all
        } else if relativePath.isEmpty {
            base = all
        } else {
            base = all.filter {
                $0.relativePath.hasPrefix(relativePath + "/")
            }
        }

        var results: [FileItem] = []
        for var item in base {
            var matched = item.name.localizedCaseInsensitiveContains(query)
                || (item.language?.localizedCaseInsensitiveContains(query) ?? false)
                || store.tags(forRelativePath: item.relativePath)
                    .contains { $0.name.localizedCaseInsensitiveContains(query) }
            if !item.isDirectory, item.size <= 1_000_000, isTextSearchable(item),
               let data = try? Data(contentsOf: item.url),
               !data.prefix(8192).contains(0),
               let content = String(data: data, encoding: .utf8)
                   ?? String(data: data, encoding: .shiftJIS),
               let range = content.range(of: query, options: .caseInsensitive) {
                matched = true
                item.excerpt = excerpt(in: content, around: range)
            }
            if matched {
                results.append(item)
            }
            if results.count >= 200 { break }
        }
        return FileOps.sorted(results, by: sortOrder)
    }

    private func isTextSearchable(_ item: FileItem) -> Bool {
        let binaryExtensions = [
            "zip", "ipa", "png", "jpg", "jpeg", "gif", "heic", "webp",
            "pdf", "mp3", "wav", "m4a", "mp4", "mov", "dylib", "so", "o", "a",
        ]
        return !binaryExtensions.contains(item.pathExtension)
    }

    private func excerpt(in content: String, around range: Range<String.Index>) -> String {
        let start = content.index(range.lowerBound, offsetBy: -30, limitedBy: content.startIndex)
            ?? content.startIndex
        let end = content.index(range.upperBound, offsetBy: 50, limitedBy: content.endIndex)
            ?? content.endIndex
        var text = String(content[start ..< end])
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespaces)
        if start != content.startIndex { text = "…" + text }
        if end != content.endIndex { text += "…" }
        return text
    }
}

// MARK: - ゴミ箱画面

private struct TrashView: View {
    @State private var items: [TrashItem] = []
    @State private var errorMessage: String?
    @State private var deleteTarget: TrashItem?
    @State private var showEmptyConfirm = false

    var body: some View {
        WithPerceptionTracking {
            let settings = WorkbenchSettings.shared
            Group {
                if items.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "trash")
                            .font(.system(size: 44))
                            .foregroundStyle(.secondary)
                        Text(settings.text("ゴミ箱は空です", "Trash is empty"))
                            .font(.headline)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List {
                        ForEach(items) { item in
                            trashRow(item, settings)
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle(settings.text("ゴミ箱", "Trash"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(settings.text("空にする", "Empty"), role: .destructive) {
                        showEmptyConfirm = true
                    }
                    .disabled(items.isEmpty)
                }
            }
            .confirmationDialog(
                Text(settings.text("ゴミ箱を空にしますか？", "Empty trash?")),
                isPresented: $showEmptyConfirm,
                titleVisibility: .visible
            ) {
                Button(settings.text("完全に削除", "Delete permanently"), role: .destructive) {
                    perform { try TrashOps.emptyTrash() }
                }
                Button(settings.text("キャンセル", "Cancel"), role: .cancel) {}
            } message: {
                Text(settings.text(
                    "この操作は取り消せません。", "This cannot be undone."
                ))
            }
            .background {
                Color.clear
                    .confirmationDialog(
                        Text(settings.text("完全に削除しますか？", "Delete permanently?")),
                        isPresented: deleteBinding,
                        titleVisibility: .visible
                    ) {
                        Button(settings.text("完全に削除", "Delete permanently"), role: .destructive) {
                            if let deleteTarget {
                                perform { try TrashOps.deletePermanently(deleteTarget) }
                            }
                            deleteTarget = nil
                        }
                        Button(settings.text("キャンセル", "Cancel"), role: .cancel) {}
                    } message: {
                        Text(deleteTarget?.record.name ?? "")
                    }
            }
            .alert(Text(settings.text("エラー", "Error")), isPresented: errorBinding) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
            .onAppear { reload() }
        }
    }

    private func trashRow(_ item: TrashItem, _ settings: WorkbenchSettings) -> some View {
        HStack(spacing: 12) {
            Image(systemName: LanguageDetector.symbolName(
                forFileName: item.record.name, isDirectory: item.isDirectory
            ))
            .font(.title3)
            .foregroundStyle(.secondary)
            .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.record.name)
                    .lineLimit(1)
                Text(item.record.originalRelativePath)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Text(settings.text("削除: ", "Deleted: ") + FileOps.formatDate(item.record.deletedAt))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Menu {
                trashMenu(item, settings)
            } label: {
                Image(systemName: "ellipsis")
                    .foregroundStyle(.secondary)
                    .frame(width: 32, height: 32)
                    .contentShape(Rectangle())
            }
        }
        .contextMenu {
            trashMenu(item, settings)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(role: .destructive) {
                deleteTarget = item
            } label: {
                Label(settings.text("完全に削除", "Delete"), systemImage: "trash")
            }
            Button {
                perform { try TrashOps.restore(item) }
            } label: {
                Label(settings.text("戻す", "Restore"), systemImage: "arrow.uturn.backward")
            }
            .tint(.green)
        }
    }

    @ViewBuilder
    private func trashMenu(_ item: TrashItem, _ settings: WorkbenchSettings) -> some View {
        Button {
            perform { try TrashOps.restore(item) }
        } label: {
            Label(settings.text("元の場所に戻す", "Restore"), systemImage: "arrow.uturn.backward")
        }
        Button(role: .destructive) {
            deleteTarget = item
        } label: {
            Label(settings.text("完全に削除", "Delete permanently"), systemImage: "trash")
        }
    }

    private var deleteBinding: Binding<Bool> {
        Binding {
            deleteTarget != nil
        } set: { presented in
            if !presented { deleteTarget = nil }
        }
    }

    private var errorBinding: Binding<Bool> {
        Binding {
            errorMessage != nil
        } set: { presented in
            if !presented { errorMessage = nil }
        }
    }

    private func reload() {
        items = TrashOps.items()
    }

    private func perform(_ action: () throws -> Void) {
        do {
            try action()
            reload()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}