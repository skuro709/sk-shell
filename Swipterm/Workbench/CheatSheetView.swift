import Perception
import SwiftUI
import UIKit

struct CheatSheetView: View {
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
    @State private var selectedCategory: CheatCategory?
    @State private var browserItem: BrowserURLItem?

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
        let filtered = filteredItems
        VStack(spacing: 0) {
            categoryChips(settings: settings)
            if selectedCategory == .sql {
                SQLDialectPicker()
                    .padding(.horizontal)
                    .padding(.bottom, 8)
            }
            if filtered.isEmpty {
                emptyState(settings: settings)
            } else {
                List {
                    ForEach(CheatCategory.allCases) { category in
                        let items = filtered.filter { $0.category == category }
                        if !items.isEmpty {
                            Section(category.title(isJapanese: settings.isJapanese)) {
                                ForEach(items) { item in
                                    NavigationLinkCompat(value: item.id, path: $path) {
                                        row(item: item, settings: settings)
                                    }
                                }
                            }
                        }
                    }
                    if !trimmedSearch.isEmpty {
                        Section {
                            googleControls(settings: settings, prominent: false)
                        }
                    }
                }
            }
        }
        .navigationTitle(settings.text("チートシート", "Cheat Sheet"))
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button {
                    close()
                } label: {
                    Image(systemName: "xmark")
                }
                .accessibilityLabel(settings.text("ターミナルへ戻る", "Back to terminal"))
            }
        }
        .sheet(item: $browserItem) { item in
            InAppBrowserView(url: item.url)
                .modifier(WorkbenchAppearanceModifier())
        }
        .searchable(
            text: $searchText,
            prompt: Text(settings.text("コマンドを検索", "Search commands"))
        )
        .navigationDestinationCompat(for: String.self, path: $path) { id in
            if let item = CheatSheetData.item(id: id) {
                CheatItemDetailView(item: item, paste: paste, canPaste: canPaste, close: close)
            }
        }
    }

    private var trimmedSearch: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var filteredItems: [CheatItem] {
        let query = trimmedSearch.lowercased()
        return CheatSheetData.items.filter { item in
            if let selectedCategory, item.category != selectedCategory {
                return false
            }
            return query.isEmpty || item.searchText.contains(query)
        }
    }

    private func categoryChips(settings: WorkbenchSettings) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip(
                    title: settings.text("すべて", "All"),
                    isSelected: selectedCategory == nil
                ) {
                    selectedCategory = nil
                }
                ForEach(CheatCategory.allCases) { category in
                    chip(
                        title: category.title(isJapanese: settings.isJapanese),
                        isSelected: selectedCategory == category
                    ) {
                        selectedCategory = category
                    }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
        }
    }

    private func chip(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(isSelected ? .semibold : .regular))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .foregroundStyle(isSelected ? Color.white : Color.primary)
                .background(
                    Capsule().fill(isSelected ? Color.accentColor : Color.secondary.opacity(0.15))
                )
        }
        .buttonStyle(.plain)
    }

    private func row(item: CheatItem, settings: WorkbenchSettings) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Text(item.title(isJapanese: settings.isJapanese))
                if item.isDangerous {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
            Text(item.description(isJapanese: settings.isJapanese))
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text(item.template(dialect: settings.sqlDialect))
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(item.isDangerous ? Color.orange : Color.secondary)
                .lineLimit(1)
        }
        .padding(.vertical, 2)
    }

    @ViewBuilder
    private func emptyState(settings: WorkbenchSettings) -> some View {
        VStack(spacing: 16) {
            Spacer()
            ContentUnavailableViewCompat(
                title: "\(settings.text("見つかりませんでした", "No Results"))",
                systemImage: "magnifyingglass"
            )
            .frame(maxHeight: 220)
            if !trimmedSearch.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    googleControls(settings: settings, prominent: true)
                }
                .padding(.horizontal)
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // ListのSection内と空状態の両方で使う。List内では行として並ぶ
    @ViewBuilder
    private func googleControls(settings: WorkbenchSettings, prominent: Bool) -> some View {
        let button = Button {
            openGoogleSearch(settings: settings)
        } label: {
            Label(
                settings.text("Googleで検索", "Search on Google"),
                systemImage: "magnifyingglass"
            )
            .frame(maxWidth: prominent ? CGFloat.infinity : nil)
        }
        if prominent {
            button.buttonStyle(.borderedProminent)
        } else {
            button
        }
        Toggle(
            settings.text("カテゴリ名を前に付ける", "Prefix the category keyword"),
            isOn: Binding(
                get: { settings.googleCategoryPrefix },
                set: { settings.googleCategoryPrefix = $0 }
            )
        )
        .disabled(selectedCategory == nil)
        Text(settings.text(
            "検索ワードはGoogleに送られます。パスワード等を入れないでください。",
            "Your search terms are sent to Google. Do not enter passwords or other secrets."
        ))
        .font(.footnote)
        .foregroundStyle(.secondary)
    }

    private func openGoogleSearch(settings: WorkbenchSettings) {
        var query = trimmedSearch
        if settings.googleCategoryPrefix, let selectedCategory {
            query = selectedCategory.searchKeyword + " " + query
        }
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        let encoded = query.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
        LinkOpener.open("https://www.google.com/search?q=" + encoded) { browserItem = $0 }
    }
}

// SQLの方言切り替え。設定に保存される
private struct SQLDialectPicker: View {
    var body: some View {
        WithPerceptionTracking {
            let settings = WorkbenchSettings.shared
            Picker(
                settings.text("SQLの方言", "SQL dialect"),
                selection: Binding(
                    get: { settings.sqlDialect },
                    set: { settings.sqlDialect = $0 }
                )
            ) {
                Text("SQLite").tag("sqlite")
                Text("MySQL").tag("mysql")
                Text("PostgreSQL").tag("postgresql")
            }
            .pickerStyle(.segmented)
        }
    }
}

private struct CheatItemDetailView: View {
    let item: CheatItem
    let paste: (String) -> Void
    let canPaste: Bool
    let close: () -> Void

    @State private var values: [String: String] = [:]
    @State private var didCopy = false
    @State private var didSaveSnippet = false

    var body: some View {
        WithPerceptionTracking {
            content
        }
    }

    @ViewBuilder
    private var content: some View {
        let settings = WorkbenchSettings.shared
        let template = item.template(dialect: settings.sqlDialect)
        let fields = PlaceholderParser.fields(in: template)
        let rendered = PlaceholderParser.render(template, values: values)
        let whereWarning = showsWhereWarning(template: template, rendered: rendered)
        Form {
            Section {
                Text(item.description(isJapanese: settings.isJapanese))
            }
            if item.category == .sql {
                Section(settings.text("SQLの方言", "SQL dialect")) {
                    SQLDialectPicker()
                }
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
            }
            Section(settings.text("コマンド", "Command")) {
                Text(rendered)
                    .font(.system(.body, design: .monospaced))
                    .foregroundStyle(item.isDangerous || whereWarning ? Color.orange : Color.primary)
                    .textSelection(.enabled)
                if whereWarning {
                    Label(
                        settings.text(
                            "条件が空です。このまま実行すると全行が対象になります。",
                            "The condition is empty. Running this affects every row."
                        ),
                        systemImage: "exclamationmark.triangle.fill"
                    )
                    .font(.footnote)
                    .foregroundStyle(.orange)
                } else if item.isDangerous {
                    Label(
                        settings.text(
                            "削除など、元に戻せない操作を含みます。実行前に内容を確認してください。",
                            "This includes an operation that cannot be undone, such as deleting. Check it before running."
                        ),
                        systemImage: "exclamationmark.triangle.fill"
                    )
                    .font(.footnote)
                    .foregroundStyle(.orange)
                }
            }
            Section {
                Button {
                    UIPasteboard.general.string = rendered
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
                    saveAsSnippet(settings: settings, template: template)
                } label: {
                    Label(
                        didSaveSnippet
                            ? settings.text("スニペットに保存しました", "Saved as snippet")
                            : settings.text("スニペットとして保存", "Save as snippet"),
                        systemImage: didSaveSnippet ? "checkmark" : "text.badge.plus"
                    )
                }
                .disabled(didSaveSnippet)
            }
        }
        .navigationTitle(item.title(isJapanese: settings.isJapanese))
        .navigationBarTitleDisplayMode(.inline)
        .onChangeCompat(of: values) {
            didCopy = false
        }
    }

    private func binding(for field: PlaceholderField) -> Binding<String> {
        Binding(
            get: { values[field.name] ?? field.defaultValue },
            set: { values[field.name] = $0 }
        )
    }

    // UPDATE / DELETEで条件が空のまま実行されそうなときに警告する
    private func showsWhereWarning(template: String, rendered: String) -> Bool {
        let upperRendered = rendered.uppercased()
        guard upperRendered.contains("UPDATE") || upperRendered.contains("DELETE") else {
            return false
        }
        if !upperRendered.contains("WHERE") {
            return true
        }
        let fields = PlaceholderParser.fields(in: template)
        guard fields.contains(where: { $0.name == "条件" }) else { return false }
        let condition = (values["条件"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return condition.isEmpty
    }

    private func saveAsSnippet(settings: WorkbenchSettings, template: String) {
        let language: String
        switch item.category {
        case .git: language = "Git"
        case .docker: language = "Docker"
        case .sql: language = "SQL"
        case .linux, .file, .package, .network: language = "Shell"
        }
        // 穴埋めのまま保存して、スニペット側でも入力できるようにする
        let snippet = Snippet(
            title: item.title(isJapanese: settings.isJapanese),
            body: template,
            detail: item.description(isJapanese: settings.isJapanese),
            language: language
        )
        WorkbenchStore.shared.upsertSnippet(snippet)
        didSaveSnippet = true
    }
}