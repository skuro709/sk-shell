import PDFKit
import Perception
import SwiftUI
import UIKit
import WebKit

struct FilePreviewView: View {
    let paste: (String) -> Void
    let canPaste: Bool

    @Environment(\.dismiss) private var dismiss
    @State private var relativePath: String
    @State private var textContent: String?
    @State private var image: UIImage?
    @State private var loaded = false
    @State private var wrapLines = true
    @State private var showRendered = true
    @State private var alert: PreviewAlert?
    @State private var nameInput = ""
    @State private var sheet: PreviewSheet?
    @State private var showDeleteConfirm = false
    @State private var imageScale: CGFloat = 1
    @State private var imageOffset: CGSize = .zero
    @GestureState private var gestureScale: CGFloat = 1
    @GestureState private var gestureOffset: CGSize = .zero

    init(relativePath: String, paste: @escaping (String) -> Void, canPaste: Bool) {
        _relativePath = State(initialValue: relativePath)
        self.paste = paste
        self.canPaste = canPaste
    }

    private enum PreviewAlert {
        case rename
        case error(String)
        case info(String)
    }

    private enum PreviewSheet: Identifiable {
        case share
        case tags

        var id: String {
            switch self {
            case .share: return "share"
            case .tags: return "tags"
            }
        }
    }

    private var url: URL {
        WorkspacePaths.workspaceURL.appendingPathComponent(relativePath)
    }

    private var item: FileItem? {
        FileOps.item(for: url)
    }

    private var pathExtension: String {
        (relativePath as NSString).pathExtension.lowercased()
    }

    private var isImage: Bool {
        ["png", "jpg", "jpeg", "gif", "heic", "webp", "bmp", "tiff"].contains(pathExtension)
    }

    private var isRenderable: Bool {
        ["md", "markdown", "html", "htm", "svg"].contains(pathExtension)
    }

    var body: some View {
        WithPerceptionTracking {
            let settings = WorkbenchSettings.shared
            content(settings)
                .navigationTitle(url.lastPathComponent)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { toolbarContent(settings) }
                .alert(Text(alertTitle(settings)), isPresented: alertBinding) {
                    alertActions(settings)
                } message: {
                    Text(alertMessage)
                }
                .confirmationDialog(
                    Text(settings.text("ゴミ箱へ移動しますか？", "Move to trash?")),
                    isPresented: $showDeleteConfirm,
                    titleVisibility: .visible
                ) {
                    Button(settings.text("ゴミ箱へ移動", "Move to trash"), role: .destructive) {
                        deleteFile()
                    }
                    Button(settings.text("キャンセル", "Cancel"), role: .cancel) {}
                }
                .sheet(item: $sheet) { sheet in
                    sheetContent(sheet, settings)
                }
                .onAppear {
                    if !loaded { load() }
                }
        }
    }

    // MARK: - 本体

    @ViewBuilder
    private func content(_ settings: WorkbenchSettings) -> some View {
        if !loaded {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if isRenderable, showRendered {
            renderedView
        } else if let image {
            imageView(image)
        } else if pathExtension == "pdf" {
            PDFPreviewView(url: url)
                .ignoresSafeArea(edges: .bottom)
        } else if let textContent {
            textView(textContent, settings)
        } else {
            binaryInfoView(settings)
        }
    }

    @ViewBuilder
    private var renderedView: some View {
        if pathExtension == "md" || pathExtension == "markdown" {
            FileWebView(
                fileURL: nil,
                html: MarkdownHTML.convert(textContent ?? ""),
                baseURL: url.deletingLastPathComponent(),
                loadKey: "md:" + relativePath
            )
        } else {
            FileWebView(
                fileURL: url,
                html: nil,
                baseURL: url.deletingLastPathComponent(),
                loadKey: "file:" + relativePath
            )
        }
    }

    private func imageView(_ image: UIImage) -> some View {
        GeometryReader { proxy in
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(width: proxy.size.width, height: proxy.size.height)
                .scaleEffect(imageScale * gestureScale)
                .offset(
                    x: imageOffset.width + gestureOffset.width,
                    y: imageOffset.height + gestureOffset.height
                )
                .gesture(
                    SimultaneousGesture(
                        MagnificationGesture()
                            .updating($gestureScale) { value, state, _ in
                                state = value
                            }
                            .onEnded { value in
                                imageScale = min(8, max(1, imageScale * value))
                                if imageScale == 1 { imageOffset = .zero }
                            },
                        DragGesture()
                            .updating($gestureOffset) { value, state, _ in
                                if imageScale > 1 { state = value.translation }
                            }
                            .onEnded { value in
                                if imageScale > 1 {
                                    imageOffset.width += value.translation.width
                                    imageOffset.height += value.translation.height
                                }
                            }
                    )
                )
                .onTapGesture(count: 2) {
                    withAnimation {
                        imageScale = imageScale > 1 ? 1 : 2
                        if imageScale == 1 { imageOffset = .zero }
                    }
                }
        }
        .clipped()
        .background(Color(.systemGroupedBackground))
    }

    private func textView(_ text: String, _ settings: WorkbenchSettings) -> some View {
        let lines = text.components(separatedBy: "\n")
        let shownLines = Array(lines.prefix(5000))
        let numberWidth = CGFloat(max(2, String(lines.count).count)) * 9 + 8
        return VStack(spacing: 0) {
            ScrollView(wrapLines ? [.vertical] : [.vertical, .horizontal]) {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(shownLines.enumerated()), id: \.offset) { index, line in
                        HStack(alignment: .top, spacing: 10) {
                            Text("\(index + 1)")
                                .font(.system(.footnote, design: .monospaced))
                                .foregroundStyle(.tertiary)
                                .frame(width: numberWidth, alignment: .trailing)
                            Text(line.isEmpty ? " " : line)
                                .font(.system(.footnote, design: .monospaced))
                                .foregroundStyle(isComment(line) ? .secondary : .primary)
                                .fixedSize(horizontal: !wrapLines, vertical: false)
                                .textSelection(.enabled)
                            if wrapLines { Spacer(minLength: 0) }
                        }
                    }
                    if lines.count > shownLines.count {
                        Text(settings.text(
                            "… 先頭5000行のみ表示しています（全\(lines.count)行）",
                            "… Showing the first 5000 lines (of \(lines.count))"
                        ))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.top, 8)
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider()
            infoBar(settings)
        }
    }

    private func isComment(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        return trimmed.hasPrefix("#") || trimmed.hasPrefix("//")
    }

    private func infoBar(_ settings: WorkbenchSettings) -> some View {
        HStack(spacing: 12) {
            if let item {
                Text(FileOps.formatSize(item.size))
                Text(FileOps.formatDate(item.modified))
                if let language = item.language {
                    Text(language)
                }
            }
            Spacer()
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Color(.secondarySystemGroupedBackground))
    }

    private func binaryInfoView(_ settings: WorkbenchSettings) -> some View {
        List {
            Section {
                VStack(spacing: 10) {
                    Image(systemName: item?.symbolName ?? "doc")
                        .font(.system(size: 48))
                        .foregroundStyle(.secondary)
                    Text(url.lastPathComponent)
                        .font(.headline)
                        .multilineTextAlignment(.center)
                    Text(settings.text(
                        "このファイルはプレビューできません。",
                        "This file cannot be previewed."
                    ))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
            }
            Section {
                if let item {
                    infoRow(settings.text("サイズ", "Size"), FileOps.formatSize(item.size))
                    infoRow(settings.text("更新日", "Modified"), FileOps.formatDate(item.modified))
                    if let language = item.language {
                        infoRow(settings.text("言語", "Language"), language)
                    }
                    infoRow(settings.text("パス", "Path"), WorkspacePaths.guestPath(for: url))
                }
            }
        }
    }

    private func infoRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .multilineTextAlignment(.trailing)
        }
    }

    // MARK: - ツールバー / メニュー

    @ToolbarContentBuilder
    private func toolbarContent(_ settings: WorkbenchSettings) -> some ToolbarContent {
        ToolbarItemGroup(placement: .navigationBarTrailing) {
            if isRenderable {
                Button {
                    showRendered.toggle()
                } label: {
                    Image(systemName: showRendered ? "eye.fill" : "eye")
                }
                .accessibilityLabel(settings.text("表示切替", "Toggle rendered view"))
            }
            Button {
                sheet = .share
            } label: {
                Image(systemName: "square.and.arrow.up")
            }
            Menu {
                menuContent(settings)
            } label: {
                Image(systemName: "ellipsis.circle")
            }
        }
    }

    @ViewBuilder
    private func menuContent(_ settings: WorkbenchSettings) -> some View {
        let store = WorkbenchStore.shared
        if textContent != nil {
            Button {
                wrapLines.toggle()
            } label: {
                Label(
                    settings.text("行を折り返す", "Wrap lines"),
                    systemImage: wrapLines ? "checkmark" : "text.alignleft"
                )
            }
            Button {
                UIPasteboard.general.string = textContent
            } label: {
                Label(settings.text("全文をコピー", "Copy all"), systemImage: "doc.on.doc")
            }
            Button {
                saveAsSnippet(settings)
            } label: {
                Label(settings.text("スニペットとして保存", "Save as snippet"), systemImage: "square.and.pencil")
            }
            Divider()
        }
        Button {
            sheet = .share
        } label: {
            Label(settings.text("共有", "Share"), systemImage: "square.and.arrow.up")
        }
        Button {
            sheet = .share
        } label: {
            Label(settings.text("他のアプリで開く", "Open in other app"), systemImage: "arrow.up.right.square")
        }
        Button {
            UIPasteboard.general.string = WorkspacePaths.guestPath(for: url)
        } label: {
            Label(settings.text("パスをコピー", "Copy path"), systemImage: "link")
        }
        Button {
            paste(WorkspacePaths.shellQuoted(WorkspacePaths.guestPath(for: url)))
        } label: {
            Label(settings.text("パスをターミナルへ貼る", "Paste path to terminal"), systemImage: "terminal")
        }
        .disabled(!canPaste)
        Divider()
        Button {
            nameInput = url.lastPathComponent
            alert = .rename
        } label: {
            Label(settings.text("名前を変更", "Rename"), systemImage: "pencil")
        }
        Button {
            sheet = .tags
        } label: {
            Label(settings.text("タグ", "Tags"), systemImage: "tag")
        }
        Button {
            store.toggleFavorite(relativePath: relativePath)
        } label: {
            Label(
                store.isFavorite(relativePath: relativePath)
                    ? settings.text("お気に入りから外す", "Remove from favorites")
                    : settings.text("お気に入りに追加", "Add to favorites"),
                systemImage: store.isFavorite(relativePath: relativePath) ? "star.fill" : "star"
            )
        }
        Divider()
        Button(role: .destructive) {
            showDeleteConfirm = true
        } label: {
            Label(settings.text("ゴミ箱へ移動", "Move to trash"), systemImage: "trash")
        }
    }

    // MARK: - アラート / シート

    private var alertBinding: Binding<Bool> {
        Binding {
            alert != nil
        } set: { presented in
            if !presented { alert = nil }
        }
    }

    private func alertTitle(_ settings: WorkbenchSettings) -> String {
        switch alert {
        case .rename:
            return settings.text("名前を変更", "Rename")
        case .error:
            return settings.text("エラー", "Error")
        case .info, nil:
            return ""
        }
    }

    private var alertMessage: String {
        switch alert {
        case let .error(message), let .info(message):
            return message
        case .rename, nil:
            return ""
        }
    }

    @ViewBuilder
    private func alertActions(_ settings: WorkbenchSettings) -> some View {
        switch alert {
        case .rename:
            TextField(settings.text("名前", "Name"), text: $nameInput)
                .autocorrectionDisabled()
            Button(settings.text("キャンセル", "Cancel"), role: .cancel) {}
            Button(settings.text("変更", "Rename")) {
                performRename(settings)
            }
        case .error, .info, nil:
            Button("OK", role: .cancel) {}
        }
    }

    @ViewBuilder
    private func sheetContent(_ sheet: PreviewSheet, _ settings: WorkbenchSettings) -> some View {
        switch sheet {
        case .share:
            ShareSheet(items: [url])
        case .tags:
            NavigationStackCompat {
                TagPickerView(selectedTagIDs: Binding {
                    WorkbenchStore.shared.tags(forRelativePath: relativePath).map(\.id)
                } set: { tagIDs in
                    WorkbenchStore.shared.setTags(tagIDs, forRelativePath: relativePath)
                })
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(settings.text("完了", "Done")) { self.sheet = nil }
                    }
                }
            }
        }
    }

    // MARK: - 操作

    private func load() {
        loaded = true
        if isImage {
            image = UIImage(contentsOfFile: url.path)
            if image != nil { return }
        }
        if pathExtension == "pdf" { return }
        guard let item, item.size <= 2_000_000,
              let data = try? Data(contentsOf: url),
              !data.prefix(8192).contains(0)
        else { return }
        textContent = String(data: data, encoding: .utf8)
            ?? String(data: data, encoding: .shiftJIS)
    }

    private func performRename(_ settings: WorkbenchSettings) {
        let newName = nameInput.trimmingCharacters(in: .whitespaces)
        guard FileOps.isValidName(newName), newName != url.lastPathComponent,
              let item
        else { return }
        do {
            try FileOps.rename(item, to: newName)
            let parent = (relativePath as NSString).deletingLastPathComponent
            relativePath = parent.isEmpty ? newName : parent + "/" + newName
        } catch {
            alert = .error(error.localizedDescription)
        }
    }

    private func deleteFile() {
        guard let item else { return }
        do {
            try TrashOps.moveToTrash(item)
            dismiss()
        } catch {
            alert = .error(error.localizedDescription)
        }
    }

    private func saveAsSnippet(_ settings: WorkbenchSettings) {
        guard let textContent else { return }
        let detected = LanguageDetector.language(forFileName: url.lastPathComponent)
        let language = detected.flatMap { Snippet.languages.contains($0) ? $0 : nil } ?? "Other"
        let snippet = Snippet(
            title: url.lastPathComponent,
            body: textContent,
            language: language
        )
        WorkbenchStore.shared.upsertSnippet(snippet)
        alert = .info(settings.text("スニペットとして保存しました。", "Saved as a snippet."))
    }
}

// MARK: - PDF / Web 表示

private struct PDFPreviewView: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.document = PDFDocument(url: url)
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {}
}

private struct FileWebView: UIViewRepresentable {
    var fileURL: URL?
    var html: String?
    var baseURL: URL
    var loadKey: String

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.backgroundColor = .systemBackground
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        guard context.coordinator.loadedKey != loadKey else { return }
        context.coordinator.loadedKey = loadKey
        if let fileURL {
            webView.loadFileURL(fileURL, allowingReadAccessTo: baseURL)
        } else if let html {
            webView.loadHTMLString(html, baseURL: baseURL)
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    final class Coordinator {
        var loadedKey: String?
    }
}

// MARK: - 簡易Markdown変換

enum MarkdownHTML {
    static func convert(_ markdown: String) -> String {
        var body = ""
        var inCodeBlock = false
        var codeBuffer: [String] = []
        var openList: String?

        func closeList() {
            if let openList {
                body += "</\(openList)>\n"
            }
            openList = nil
        }

        for rawLine in markdown.components(separatedBy: "\n") {
            let line = rawLine
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if trimmed.hasPrefix("```") {
                if inCodeBlock {
                    body += "<pre><code>" + escape(codeBuffer.joined(separator: "\n")) + "</code></pre>\n"
                    codeBuffer = []
                    inCodeBlock = false
                } else {
                    closeList()
                    inCodeBlock = true
                }
                continue
            }
            if inCodeBlock {
                codeBuffer.append(line)
                continue
            }
            if trimmed.isEmpty {
                closeList()
                continue
            }
            if trimmed == "---" || trimmed == "***" || trimmed == "___" {
                closeList()
                body += "<hr>\n"
                continue
            }
            if let heading = headingLevel(trimmed) {
                closeList()
                let text = String(trimmed.dropFirst(heading + 1))
                body += "<h\(heading)>" + inline(text) + "</h\(heading)>\n"
                continue
            }
            if trimmed.hasPrefix("> ") || trimmed == ">" {
                closeList()
                body += "<blockquote>" + inline(String(trimmed.dropFirst(min(2, trimmed.count)))) + "</blockquote>\n"
                continue
            }
            if let item = unorderedItem(trimmed) {
                if openList != "ul" {
                    closeList()
                    body += "<ul>\n"
                    openList = "ul"
                }
                body += "<li>" + inline(item) + "</li>\n"
                continue
            }
            if let item = orderedItem(trimmed) {
                if openList != "ol" {
                    closeList()
                    body += "<ol>\n"
                    openList = "ol"
                }
                body += "<li>" + inline(item) + "</li>\n"
                continue
            }
            closeList()
            body += "<p>" + inline(trimmed) + "</p>\n"
        }
        if inCodeBlock {
            body += "<pre><code>" + escape(codeBuffer.joined(separator: "\n")) + "</code></pre>\n"
        }
        closeList()

        return """
        <!DOCTYPE html>
        <html><head><meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <style>
        body { font-family: -apple-system, sans-serif; margin: 16px; line-height: 1.6; word-wrap: break-word; }
        pre { background: rgba(128,128,128,0.15); padding: 12px; border-radius: 8px; overflow-x: auto; }
        code { font-family: ui-monospace, monospace; font-size: 0.9em; }
        p code, li code { background: rgba(128,128,128,0.15); padding: 1px 5px; border-radius: 4px; }
        blockquote { border-left: 3px solid rgba(128,128,128,0.5); margin-left: 0; padding-left: 12px; color: gray; }
        img { max-width: 100%; }
        a { color: #0a84ff; }
        @media (prefers-color-scheme: dark) { body { background: #000; color: #fff; } }
        </style></head><body>
        \(body)
        </body></html>
        """
    }

    private static func headingLevel(_ line: String) -> Int? {
        var level = 0
        for character in line {
            if character == "#" {
                level += 1
            } else {
                break
            }
        }
        guard (1 ... 6).contains(level), line.count > level else { return nil }
        let after = line[line.index(line.startIndex, offsetBy: level)]
        return after == " " ? level : nil
    }

    private static func unorderedItem(_ line: String) -> String? {
        for prefix in ["- ", "* ", "+ "] where line.hasPrefix(prefix) {
            var item = String(line.dropFirst(2))
            if item.hasPrefix("[ ] ") || item.hasPrefix("[x] ") || item.hasPrefix("[X] ") {
                item = String(item.dropFirst(4))
            }
            return item
        }
        return nil
    }

    private static func orderedItem(_ line: String) -> String? {
        var digits = ""
        for character in line {
            if character.isNumber {
                digits.append(character)
            } else {
                break
            }
        }
        guard !digits.isEmpty else { return nil }
        let rest = String(line.dropFirst(digits.count))
        if rest.hasPrefix(". ") {
            return String(rest.dropFirst(2))
        }
        return nil
    }

    private static func escape(_ text: String) -> String {
        text
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }

    private static func inline(_ text: String) -> String {
        var result = escape(text)
        let rules: [(String, String)] = [
            ("`([^`]+)`", "<code>$1</code>"),
            ("!\\[([^\\]]*)\\]\\(([^)]+)\\)", "<img alt=\"$1\" src=\"$2\">"),
            ("\\[([^\\]]+)\\]\\(([^)]+)\\)", "<a href=\"$2\">$1</a>"),
            ("\\*\\*([^*]+)\\*\\*", "<strong>$1</strong>"),
            ("__([^_]+)__", "<strong>$1</strong>"),
            ("\\*([^*]+)\\*", "<em>$1</em>"),
            ("~~([^~]+)~~", "<del>$1</del>"),
        ]
        for (pattern, template) in rules {
            result = result.replacingOccurrences(
                of: pattern, with: template, options: .regularExpression
            )
        }
        return result
    }
}
