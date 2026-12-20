import Perception
import SwiftUI
import UIKit
import WebKit

enum WorkbenchByteFormatter {
    static func string(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        formatter.allowedUnits = [.useKB, .useMB, .useGB, .useTB]
        return formatter.string(fromByteCount: bytes)
    }
}

enum WorkbenchDirectorySize {
    // 再帰的に実ファイルの割り当てサイズを合計する
    nonisolated static func size(of url: URL, excluding excluded: URL? = nil) -> Int64 {
        let keys: [URLResourceKey] = [.isRegularFileKey, .totalFileAllocatedSizeKey, .fileSizeKey]
        guard let enumerator = FileManager.default.enumerator(
            at: url,
            includingPropertiesForKeys: keys,
            options: [],
            errorHandler: { _, _ in true }
        ) else { return 0 }

        let excludedPath = excluded?.standardizedFileURL.path
        var total: Int64 = 0
        for case let fileURL as URL in enumerator {
            if let excludedPath, fileURL.standardizedFileURL.path == excludedPath {
                enumerator.skipDescendants()
                continue
            }
            guard let values = try? fileURL.resourceValues(forKeys: Set(keys)),
                  values.isRegularFile == true
            else { continue }
            total += Int64(values.totalFileAllocatedSize ?? values.fileSize ?? 0)
        }
        return total
    }

    nonisolated static func size(of urls: [URL]) -> Int64 {
        urls.reduce(0) { $0 + size(of: $1) }
    }
}

private enum CacheCategory: String, CaseIterable, Identifiable {
    case temporary
    case caches
    case browser
    case logs
    case other

    var id: String { rawValue }

    func title(settings: WorkbenchSettings) -> String {
        switch self {
        case .temporary: settings.text("一時ファイル", "Temporary Files")
        case .caches: settings.text("アプリキャッシュ", "App Cache")
        case .browser: settings.text("ブラウザデータ", "Browser Data")
        case .logs: settings.text("ログ", "Logs")
        case .other: settings.text("その他", "Other")
        }
    }

    var color: Color {
        switch self {
        case .temporary: .blue
        case .caches: .teal
        case .browser: .purple
        case .logs: .orange
        case .other: .gray
        }
    }

    private nonisolated static var libraryURL: URL {
        FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0]
    }

    private nonisolated static var cachesURL: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
    }

    private nonisolated static var browserCacheURL: URL {
        cachesURL.appendingPathComponent("WebKit", isDirectory: true)
    }

    // サイズ計算の対象。ブラウザデータはWebKit配下の実サイズで近似する
    nonisolated func size() -> Int64 {
        switch self {
        case .temporary:
            WorkbenchDirectorySize.size(of: FileManager.default.temporaryDirectory)
        case .caches:
            // ブラウザデータと二重に数えないようWebKit配下を除く
            WorkbenchDirectorySize.size(of: Self.cachesURL, excluding: Self.browserCacheURL)
        case .browser:
            WorkbenchDirectorySize.size(of: [
                Self.libraryURL.appendingPathComponent("WebKit", isDirectory: true),
                Self.browserCacheURL,
            ])
        case .logs:
            WorkbenchDirectorySize.size(of: Self.libraryURL.appendingPathComponent("Logs", isDirectory: true))
        case .other:
            WorkbenchDirectorySize.size(of: [
                Self.libraryURL.appendingPathComponent("Cookies", isDirectory: true),
                Self.libraryURL.appendingPathComponent("Saved Application State", isDirectory: true),
            ])
        }
    }

    // Workspace・Application Support・Documentsには触れない
    nonisolated func deleteContents() {
        switch self {
        case .temporary:
            Self.removeChildren(of: FileManager.default.temporaryDirectory)
        case .caches:
            Self.removeChildren(of: Self.cachesURL, excluding: Self.browserCacheURL)
        case .browser:
            break // WKWebsiteDataStore経由で削除する
        case .logs:
            Self.removeChildren(of: Self.libraryURL.appendingPathComponent("Logs", isDirectory: true))
        case .other:
            Self.removeChildren(of: Self.libraryURL.appendingPathComponent("Cookies", isDirectory: true))
            Self.removeChildren(
                of: Self.libraryURL.appendingPathComponent("Saved Application State", isDirectory: true)
            )
        }
    }

    private nonisolated static func removeChildren(of directory: URL, excluding excluded: URL? = nil) {
        let fileManager = FileManager.default
        guard let children = try? fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil,
            options: []
        ) else { return }
        let excludedPath = excluded?.standardizedFileURL.path
        for child in children {
            if let excludedPath, child.standardizedFileURL.path == excludedPath {
                continue
            }
            try? fileManager.removeItem(at: child)
        }
    }
}

private struct CacheSizes: Sendable {
    var byCategory: [CacheCategory: Int64] = [:]
    var workspace: Int64 = 0
    var support: Int64 = 0
}

struct CacheView: View {
    @State private var sizes = CacheSizes()
    @State private var selected: Set<CacheCategory> = Set(CacheCategory.allCases)
    @State private var isConfirmingDelete = false
    @State private var isDeleting = false
    @State private var recountGeneration = 0

    private var deletableTotal: Int64 {
        CacheCategory.allCases.reduce(0) { $0 + (sizes.byCategory[$1] ?? 0) }
    }

    private var selectedTotal: Int64 {
        selected.reduce(0) { $0 + (sizes.byCategory[$1] ?? 0) }
    }

    var body: some View {
        WithPerceptionTracking {
            let settings = WorkbenchSettings.shared
            List {
                Section {
                    chart(settings: settings)
                        .frame(maxWidth: .infinity)
                        .listRowBackground(Color.clear)
                }
                Section {
                    ForEach(CacheCategory.allCases) { category in
                        categoryRow(category, settings: settings)
                    }
                    Button {
                        if selected.count == CacheCategory.allCases.count {
                            selected = []
                        } else {
                            selected = Set(CacheCategory.allCases)
                        }
                    } label: {
                        Text(verbatim: selected.count == CacheCategory.allCases.count
                            ? settings.text("すべて解除", "Deselect All")
                            : settings.text("すべて選択", "Select All"))
                    }
                } header: {
                    Text(verbatim: settings.text("削除できる項目", "Deletable"))
                }
                Section {
                    Button(role: .destructive) {
                        isConfirmingDelete = true
                    } label: {
                        HStack {
                            Text(verbatim: settings.text("選択したキャッシュを削除", "Delete Selected Cache"))
                            Spacer()
                            if isDeleting {
                                ProgressView()
                            } else {
                                Text(verbatim: WorkbenchByteFormatter.string(selectedTotal))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .disabled(selected.isEmpty || selectedTotal == 0 || isDeleting)
                }
                Section {
                    sizeRow(
                        title: "Workspace",
                        bytes: sizes.workspace
                    )
                    sizeRow(
                        title: settings.text("スニペット・タグ", "Snippets & Tags"),
                        bytes: sizes.support
                    )
                } header: {
                    Text(verbatim: settings.text("削除できない項目", "Not Deletable"))
                } footer: {
                    Text(verbatim: settings.text(
                        "Workspace、スニペット、タグ、Linuxコンテナのデータは削除されません。",
                        "Workspace files, snippets, tags, and Linux container data are not deleted."
                    ))
                }
            }
            .navigationTitle(settings.text("キャッシュ削除", "Delete Cache"))
            .navigationBarTitleDisplayMode(.inline)
            .confirmationDialog(
                settings.text("キャッシュを削除しますか？", "Delete cache?"),
                isPresented: $isConfirmingDelete,
                titleVisibility: .visible
            ) {
                Button(settings.text("削除", "Delete"), role: .destructive) {
                    deleteSelected()
                }
                Button(settings.text("キャンセル", "Cancel"), role: .cancel) {}
            } message: {
                Text(verbatim: settings.text(
                    "\(WorkbenchByteFormatter.string(selectedTotal)) を削除します。",
                    "\(WorkbenchByteFormatter.string(selectedTotal)) will be deleted."
                ))
            }
            .onAppear {
                WorkbenchStore.shared.pruneMissingFiles()
                recount()
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
                recount()
            }
        }
    }

    private func chart(settings: WorkbenchSettings) -> some View {
        ZStack {
            Circle()
                .stroke(Color(.systemGray5), lineWidth: 28)
            ForEach(segments, id: \.category) { segment in
                Circle()
                    .trim(from: segment.start, to: segment.end)
                    .stroke(segment.category.color, style: StrokeStyle(lineWidth: 28, lineCap: .butt))
                    .rotationEffect(.degrees(-90))
            }
            VStack(spacing: 2) {
                Text(verbatim: WorkbenchByteFormatter.string(deletableTotal))
                    .font(.title3.weight(.semibold))
                    .monospacedDigit()
                Text(verbatim: settings.text("削除可能", "Deletable"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: 180, height: 180)
        .padding(.vertical, 12)
    }

    private struct Segment {
        let category: CacheCategory
        let start: CGFloat
        let end: CGFloat
    }

    private var segments: [Segment] {
        let total = deletableTotal
        guard total > 0 else { return [] }
        var result: [Segment] = []
        var cursor: CGFloat = 0
        for category in CacheCategory.allCases {
            let bytes = sizes.byCategory[category] ?? 0
            guard bytes > 0 else { continue }
            let fraction = CGFloat(bytes) / CGFloat(total)
            let gap: CGFloat = fraction > 0.02 ? 0.004 : 0
            result.append(Segment(category: category, start: cursor, end: cursor + fraction - gap))
            cursor += fraction
        }
        return result
    }

    private func categoryRow(_ category: CacheCategory, settings: WorkbenchSettings) -> some View {
        Button {
            if selected.contains(category) {
                selected.remove(category)
            } else {
                selected.insert(category)
            }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: selected.contains(category) ? "checkmark.square.fill" : "square")
                    .foregroundStyle(selected.contains(category) ? Color.accentColor : Color.secondary)
                Circle()
                    .fill(category.color)
                    .frame(width: 10, height: 10)
                Text(verbatim: category.title(settings: settings))
                    .foregroundStyle(.primary)
                Spacer()
                Text(verbatim: WorkbenchByteFormatter.string(sizes.byCategory[category] ?? 0))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func sizeRow(title: String, bytes: Int64) -> some View {
        HStack {
            Text(verbatim: title)
            Spacer()
            Text(verbatim: WorkbenchByteFormatter.string(bytes))
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
    }

    private func recount() {
        recountGeneration += 1
        let generation = recountGeneration
        let categories = CacheCategory.allCases
        let workspaceURL = WorkspacePaths.workspaceURL
        let supportURL = WorkspacePaths.supportURL
        Task {
            let computed = await Task.detached(priority: .utility) { () -> CacheSizes in
                var result = CacheSizes()
                for category in categories {
                    result.byCategory[category] = category.size()
                }
                result.workspace = WorkbenchDirectorySize.size(of: workspaceURL)
                result.support = WorkbenchDirectorySize.size(of: supportURL)
                return result
            }.value
            guard generation == recountGeneration else { return }
            sizes = computed
        }
    }

    private func deleteSelected() {
        let targets = selected
        guard !targets.isEmpty else { return }
        isDeleting = true
        Task {
            await Task.detached(priority: .utility) {
                for category in targets where category != .browser {
                    category.deleteContents()
                }
            }.value
            if targets.contains(.browser) {
                await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                    WKWebsiteDataStore.default().removeData(
                        ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(),
                        modifiedSince: .distantPast
                    ) {
                        continuation.resume()
                    }
                }
            }
            isDeleting = false
            recount()
        }
    }
}
