import Perception
import SwiftUI
import UIKit

private enum PasscodeSheetKind: Identifiable {
    case enable
    case disable
    case changeDigits(Int)
    case changeCode

    var id: String {
        switch self {
        case .enable: "enable"
        case .disable: "disable"
        case let .changeDigits(digits): "changeDigits-\(digits)"
        case .changeCode: "changeCode"
        }
    }
}

// 確認 → 設定の順に進むシート。キャンセルした場合は何も変更しない
private struct PasscodeFlowView: View {
    let kind: PasscodeSheetKind
    let onClose: () -> Void

    @State private var isVerified: Bool

    init(kind: PasscodeSheetKind, onClose: @escaping () -> Void) {
        self.kind = kind
        self.onClose = onClose
        if case .enable = kind {
            _isVerified = State(initialValue: true)
        } else {
            _isVerified = State(initialValue: false)
        }
    }

    var body: some View {
        WithPerceptionTracking {
            let settings = WorkbenchSettings.shared
            if !isVerified {
                PasscodeVerifyView(
                    title: settings.text("現在のパスコードを入力", "Enter your current passcode"),
                    onSuccess: {
                        if case .disable = kind {
                            PasscodeStore.clear()
                            settings.passcodeEnabled = false
                            onClose()
                        } else {
                            isVerified = true
                        }
                    },
                    onCancel: onClose
                )
            } else {
                PasscodeSetupView(
                    initialDigits: initialDigits(settings: settings),
                    onFinish: { code, digits in
                        PasscodeStore.set(code)
                        settings.passcodeDigits = digits
                        settings.passcodeEnabled = true
                        onClose()
                    },
                    onCancel: onClose
                )
            }
        }
    }

    private func initialDigits(settings: WorkbenchSettings) -> Int {
        if case let .changeDigits(digits) = kind {
            return digits
        }
        return settings.passcodeDigits
    }
}

// 既存の設定Formへそのまま追加するセクション群
struct WorkbenchSettingsSections: View {
    @State private var passcodeSheet: PasscodeSheetKind?
    @State private var workspaceSize: Int64?

    var body: some View {
        WithPerceptionTracking {
            @Perception.Bindable var settings = WorkbenchSettings.shared
            Group {
                securitySection(settings: $settings)
                appearanceSection(settings: $settings)
                browserSection(settings: $settings)
                storageSection(settings: $settings)
                supportSection(settings: settings)
                infoSection(settings: settings)
            }
        }
    }

    private func securitySection(settings: Perception.Bindable<WorkbenchSettings>) -> some View {
        let value = settings.wrappedValue
        return Section {
            VStack(alignment: .leading, spacing: 4) {
                Toggle(isOn: Binding {
                    value.passcodeEnabled
                } set: { isOn in
                    // 実際の切り替えはフロー完了時に行う
                    passcodeSheet = isOn ? .enable : .disable
                }) {
                    Text(verbatim: value.text("パスコード", "Passcode"))
                }
                Text(verbatim: value.text(
                    "他アプリへ切り替えたときと、アプリスイッチャーで5分以上経過したときに求めます",
                    "Required when you switch to another app, or after 5 minutes in the app switcher."
                ))
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
            .sheet(item: $passcodeSheet) { kind in
                PasscodeFlowView(kind: kind) {
                    passcodeSheet = nil
                }
            }
            if value.passcodeEnabled {
                Picker(value.text("桁数", "Digits"), selection: Binding {
                    value.passcodeDigits
                } set: { digits in
                    if digits != value.passcodeDigits {
                        passcodeSheet = .changeDigits(digits)
                    }
                }) {
                    ForEach(4 ... 6, id: \.self) { count in
                        Text(verbatim: value.text("\(count)桁", "\(count) digits")).tag(count)
                    }
                }
                Button {
                    passcodeSheet = .changeCode
                } label: {
                    HStack {
                        Text(verbatim: value.text("パスコードを変更", "Change Passcode"))
                            .foregroundStyle(.primary)
                        Spacer()
                        Image(systemName: "chevron.forward")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        } header: {
            Text(verbatim: value.text("セキュリティ", "Security"))
        }
    }

    private func appearanceSection(settings: Perception.Bindable<WorkbenchSettings>) -> some View {
        let value = settings.wrappedValue
        let _ = value.appearance
        let _ = value.language
        return Section {
            Picker(value.text("モード", "Appearance"), selection: settings.appearance) {
                Text(verbatim: value.text("ライト", "Light")).tag(AppearanceMode.light)
                Text(verbatim: value.text("ダーク", "Dark")).tag(AppearanceMode.dark)
                Text(verbatim: value.text("システム", "System")).tag(AppearanceMode.system)
            }
            Picker(value.text("言語", "Language"), selection: settings.language) {
                Text(verbatim: "日本語").tag(LanguageMode.japanese)
                Text(verbatim: "English").tag(LanguageMode.english)
                Text(verbatim: value.text("システム", "System")).tag(LanguageMode.system)
            }
        } header: {
            Text(verbatim: value.text("表示・言語", "Appearance & Language"))
        }
    }

    private func browserSection(settings: Perception.Bindable<WorkbenchSettings>) -> some View {
        let value = settings.wrappedValue
        let _ = value.browser
        return Section {
            Picker(value.text("ウェブブラウザ", "Web Browser"), selection: settings.browser) {
                Text(verbatim: value.text("アプリ内ブラウザ", "In-App Browser")).tag(BrowserMode.inApp)
                Text(verbatim: value.text("外部ブラウザ（Safari）", "External Browser (Safari)"))
                    .tag(BrowserMode.external)
            }
        } header: {
            Text(verbatim: value.text("ブラウザ", "Browser"))
        }
    }

    private func storageSection(settings: Perception.Bindable<WorkbenchSettings>) -> some View {
        let value = settings.wrappedValue
        let _ = value.showHiddenFiles
        return Section {
            NavigationLink(destination: CacheView()) {
                Text(verbatim: value.text("キャッシュ削除", "Delete Cache"))
            }
            HStack {
                Text(verbatim: value.text("Workspaceの使用量", "Workspace Usage"))
                Spacer()
                Text(verbatim: workspaceSize.map(WorkbenchByteFormatter.string)
                    ?? value.text("計算中…", "Calculating…"))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .onAppear {
                recountWorkspaceSize()
            }
            Toggle(isOn: settings.showHiddenFiles) {
                Text(verbatim: value.text("隠しファイルを表示", "Show Hidden Files"))
            }
        } header: {
            Text(verbatim: value.text("ストレージ", "Storage"))
        }
    }

    private func supportSection(settings: WorkbenchSettings) -> some View {
        Section {
            NavigationLink(destination: RepositoryPageView()) {
                Text(verbatim: settings.text("リポジトリ", "Repository"))
            }
            NavigationLink(destination: SupportPageView()) {
                Text(verbatim: settings.text("要望・不具合", "Requests & Bug Reports"))
            }
        } header: {
            Text(verbatim: settings.text("サポート", "Support"))
        }
    }

    private func infoSection(settings: WorkbenchSettings) -> some View {
        Section {
            NavigationLink(destination: LicensePageView()) {
                Text(verbatim: settings.text("ライセンス", "License"))
            }
            HStack {
                Text(verbatim: settings.text("バージョン", "Version"))
                Spacer()
                Text(verbatim: Self.versionText)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        } header: {
            Text(verbatim: settings.text("情報", "About"))
        }
    }

    private static var versionText: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "-"
        let build = info?["CFBundleVersion"] as? String ?? "-"
        return "\(version) (\(build))"
    }

    private func recountWorkspaceSize() {
        let workspaceURL = WorkspacePaths.workspaceURL
        Task {
            workspaceSize = await Task.detached(priority: .utility) {
                WorkbenchDirectorySize.size(of: workspaceURL)
            }.value
        }
    }
}

private struct PrivacyCoverView: View {
    var body: some View {
        ZStack {
            Color(.systemBackground)
                .ignoresSafeArea()
            VStack(spacing: 16) {
                Image(systemName: "terminal")
                    .font(.system(size: 44, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 96, height: 96)
                    .background(Color.accentColor)
                    .clipShape(RoundedRectangle(cornerRadius: 22))
                VStack(spacing: 4) {
                    Text(verbatim: AppConfig.appName)
                        .font(.title2.weight(.semibold))
                    Text(verbatim: AppConfig.subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

private struct LocaleEnvironmentModifier: ViewModifier {
    let locale: Locale?

    @ViewBuilder
    func body(content: Content) -> some View {
        if let locale {
            content.environment(\.locale, locale)
        } else {
            content
        }
    }
}

// 外観・言語・アプリ内ブラウザ・パスコードロックをアプリ全体へ適用する
struct WorkbenchRootModifier: ViewModifier {
    @State private var isLocked: Bool
    @State private var isCoverVisible = false
    @State private var resignDate: Date?
    @State private var didEnterBackground = false

    init() {
        // 再起動時はロック状態から始める
        _isLocked = State(initialValue: WorkbenchSettings.shared.passcodeEnabled)
    }

    func body(content: Content) -> some View {
        WithPerceptionTracking {
            let settings = WorkbenchSettings.shared
            let browserURL = BrowserPresenter.shared.presentedURL
            ZStack {
                content
                if settings.passcodeEnabled && isCoverVisible {
                    PrivacyCoverView()
                        .transition(.opacity)
                } else if settings.passcodeEnabled && isLocked {
                    PasscodeEntryView(
                        digits: settings.passcodeDigits,
                        title: settings.text("パスコードを入力", "Enter your passcode")
                    ) { code in
                        guard PasscodeStore.verify(code) else { return false }
                        isLocked = false
                        return true
                    }
                    .transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.2), value: isLocked)
            .animation(.easeInOut(duration: 0.2), value: isCoverVisible)
            .preferredColorScheme(settings.colorScheme)
            .modifier(LocaleEnvironmentModifier(locale: settings.locale))
            .sheet(isPresented: Binding {
                browserURL != nil
            } set: { isPresented in
                if !isPresented {
                    BrowserPresenter.shared.presentedURL = nil
                }
            }) {
                if let browserURL {
                    InAppBrowserView(url: browserURL)
                }
            }
            .onReceive(
                NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)
            ) { _ in
                resignDate = Date()
                if settings.passcodeEnabled {
                    // アプリスイッチャーのスナップショットに中身を写さない
                    // シートはオーバーレイより上に表示されるためブラウザも閉じる
                    isCoverVisible = true
                    BrowserPresenter.shared.presentedURL = nil
                }
            }
            .onReceive(
                NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)
            ) { _ in
                didEnterBackground = true
                if settings.passcodeEnabled {
                    isCoverVisible = true
                }
            }
            .onReceive(
                NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)
            ) { _ in
                if settings.passcodeEnabled {
                    // 他アプリへ切り替えた場合、または非アクティブが5分以上の場合にロックする
                    let resignedLongEnough = resignDate.map {
                        Date().timeIntervalSince($0) >= 300
                    } ?? false
                    if didEnterBackground || resignedLongEnough {
                        isLocked = true
                    }
                }
                isCoverVisible = false
                didEnterBackground = false
                resignDate = nil
            }
        }
    }
}
