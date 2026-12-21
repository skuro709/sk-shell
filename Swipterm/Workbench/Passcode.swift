import CryptoKit
import Perception
import Security
import SwiftUI
import UIKit

// パスコードは平文で保存せず、ランダムなソルト付きSHA256ハッシュをKeychainへ保存する
enum PasscodeStore {
    private static var service: String {
        (Bundle.main.bundleIdentifier ?? "sk-shell") + ".passcode"
    }

    private static let account = "passcode"
    private static let saltLength = 16

    private static var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }

    static func set(_ code: String) {
        var salt = [UInt8](repeating: 0, count: saltLength)
        if SecRandomCopyBytes(kSecRandomDefault, saltLength, &salt) != errSecSuccess {
            salt = (0 ..< saltLength).map { _ in UInt8.random(in: .min ... .max) }
        }
        let saltData = Data(salt)
        let stored = saltData + hash(salt: saltData, code: code)

        SecItemDelete(baseQuery as CFDictionary)
        var query = baseQuery
        query[kSecValueData as String] = stored
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(query as CFDictionary, nil)
    }

    static func verify(_ code: String) -> Bool {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let stored = item as? Data,
              stored.count > saltLength
        else { return false }

        let salt = stored.prefix(saltLength)
        let expected = stored.dropFirst(saltLength)
        let actual = hash(salt: Data(salt), code: code)
        guard actual.count == expected.count else { return false }
        var difference: UInt8 = 0
        for (lhs, rhs) in zip(actual, expected) {
            difference |= lhs ^ rhs
        }
        return difference == 0
    }

    static func clear() {
        SecItemDelete(baseQuery as CFDictionary)
    }

    private static func hash(salt: Data, code: String) -> Data {
        var input = salt
        input.append(Data(code.utf8))
        return Data(Array(SHA256.hash(data: input)))
    }
}

private struct ShakeEffect: GeometryEffect {
    var animatableData: CGFloat

    func effectValue(size: CGSize) -> ProjectionTransform {
        let offset = 10 * sin(animatableData * .pi * 6)
        return ProjectionTransform(CGAffineTransform(translationX: offset, y: 0))
    }
}

// iOS風のドット＋数字キーパッド。onCompleteがfalseを返すと震えて消去する
struct PasscodeEntryView: View {
    let digits: Int
    let title: String
    let onComplete: (String) -> Bool

    @State private var entered = ""
    @State private var showsError = false
    @State private var shakeCount: CGFloat = 0
    @State private var isChecking = false

    var body: some View {
        WithPerceptionTracking {
            let settings = WorkbenchSettings.shared
            ZStack {
                Color(.systemBackground)
                    .ignoresSafeArea()
                VStack(spacing: 24) {
                    Spacer()
                    Image(systemName: "lock.fill")
                        .font(.system(size: 34))
                        .foregroundStyle(.secondary)
                    Text(verbatim: title)
                        .font(.title3.weight(.semibold))
                        .multilineTextAlignment(.center)
                    dots
                        .modifier(ShakeEffect(animatableData: shakeCount))
                    Text(verbatim: showsError
                        ? settings.text("パスコードが違います", "Incorrect passcode")
                        : " ")
                        .font(.footnote)
                        .foregroundStyle(.red)
                    Spacer()
                    keypad
                    Spacer()
                }
                .padding(.horizontal, 32)
            }
            .onAppear {
                UIApplication.shared.sendAction(
                    #selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil
                )
            }
        }
    }

    private var dots: some View {
        HStack(spacing: 18) {
            ForEach(0 ..< digits, id: \.self) { index in
                Circle()
                    .fill(index < entered.count ? Color.primary : Color.clear)
                    .overlay(Circle().stroke(Color.primary, lineWidth: 1.5))
                    .frame(width: 14, height: 14)
            }
        }
    }

    private var keypad: some View {
        VStack(spacing: 14) {
            ForEach(0 ..< 3, id: \.self) { row in
                HStack(spacing: 24) {
                    ForEach(1 ... 3, id: \.self) { column in
                        digitButton(row * 3 + column)
                    }
                }
            }
            HStack(spacing: 24) {
                Color.clear
                    .frame(width: 72, height: 72)
                digitButton(0)
                Button {
                    deleteLast()
                } label: {
                    Image(systemName: "delete.left")
                        .font(.title2)
                        .frame(width: 72, height: 72)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: WorkbenchSettings.shared.text("削除", "Delete")))
            }
        }
    }

    private func digitButton(_ digit: Int) -> some View {
        Button {
            append(digit)
        } label: {
            Text(verbatim: "\(digit)")
                .font(.title.weight(.regular))
                .frame(width: 72, height: 72)
                .background(Color(.secondarySystemFill))
                .clipShape(Circle())
        }
        .buttonStyle(.plain)
    }

    private func append(_ digit: Int) {
        guard !isChecking, entered.count < digits else { return }
        showsError = false
        entered += "\(digit)"
        guard entered.count == digits else { return }
        isChecking = true
        let code = entered
        // 最後のドットが埋まった状態を見せてから判定する
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            if onComplete(code) {
                entered = ""
            } else {
                showsError = true
                UINotificationFeedbackGenerator().notificationOccurred(.error)
                withAnimation(.linear(duration: 0.4)) {
                    shakeCount += 1
                }
                entered = ""
            }
            isChecking = false
        }
    }

    private func deleteLast() {
        guard !isChecking, !entered.isEmpty else { return }
        entered.removeLast()
    }
}

// 桁数選択 → 入力 → 確認のセットアップフロー
struct PasscodeSetupView: View {
    let initialDigits: Int
    let onFinish: (String, Int) -> Void
    let onCancel: () -> Void

    private enum Step {
        case chooseDigits
        case enter
        case confirm
    }

    @State private var step: Step = .chooseDigits
    @State private var digits: Int
    @State private var firstCode = ""

    init(initialDigits: Int, onFinish: @escaping (String, Int) -> Void, onCancel: @escaping () -> Void) {
        self.initialDigits = initialDigits
        self.onFinish = onFinish
        self.onCancel = onCancel
        _digits = State(initialValue: (4 ... 6).contains(initialDigits) ? initialDigits : 6)
    }

    var body: some View {
        WithPerceptionTracking {
            let settings = WorkbenchSettings.shared
            NavigationView {
                Group {
                    switch step {
                    case .chooseDigits:
                        chooseDigitsView(settings: settings)
                    case .enter:
                        VStack(spacing: 0) {
                            PasscodeEntryView(
                                digits: digits,
                                title: settings.text("パスコードを入力", "Enter a passcode")
                            ) { code in
                                firstCode = code
                                step = .confirm
                                return true
                            }
                            warningText(settings: settings)
                                .padding(.horizontal, 32)
                                .padding(.bottom, 24)
                        }
                    case .confirm:
                        VStack(spacing: 0) {
                            PasscodeEntryView(
                                digits: digits,
                                title: settings.text("もう一度入力", "Enter it again")
                            ) { code in
                                guard code == firstCode else { return false }
                                onFinish(code, digits)
                                return true
                            }
                            Button(settings.text("最初から入力し直す", "Start over")) {
                                firstCode = ""
                                step = .enter
                            }
                            .padding(.bottom, 24)
                        }
                    }
                }
                .navigationTitle(settings.text("パスコード設定", "Passcode Setup"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(settings.text("キャンセル", "Cancel")) {
                            onCancel()
                        }
                    }
                }
            }
            .navigationViewStyle(.stack)
        }
    }

    private func chooseDigitsView(settings: WorkbenchSettings) -> some View {
        VStack(spacing: 28) {
            Spacer()
            Image(systemName: "lock.fill")
                .font(.system(size: 34))
                .foregroundStyle(.secondary)
            VStack(spacing: 8) {
                Text(verbatim: settings.text("パスコードの桁数", "Passcode Length"))
                    .font(.title3.weight(.semibold))
                Text(verbatim: settings.text(
                    "長いほど安全ですが、入力の手間が増えます",
                    "Longer is safer, but takes more taps to enter."
                ))
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            }
            HStack(spacing: 12) {
                ForEach(4 ... 6, id: \.self) { count in
                    Button {
                        withAnimation(.easeInOut(duration: 0.15)) {
                            digits = count
                        }
                    } label: {
                        VStack(spacing: 12) {
                            HStack(spacing: 5) {
                                ForEach(0 ..< count, id: \.self) { _ in
                                    Circle()
                                        .fill(digits == count ? Color.white : Color.secondary)
                                        .frame(width: 7, height: 7)
                                }
                            }
                            Text(verbatim: settings.text("\(count)桁", "\(count) digits"))
                                .font(.headline)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 20)
                        .foregroundStyle(digits == count ? Color.white : Color.primary)
                        .background(
                            digits == count
                                ? Color.accentColor
                                : Color(.secondarySystemGroupedBackground)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .stroke(
                                    digits == count ? Color.clear : Color.secondary.opacity(0.25),
                                    lineWidth: 1
                                )
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            warningText(settings: settings)
            Spacer()
            Button(settings.text("次へ", "Next")) {
                step = .enter
            }
            .buttonStyle(.borderedProminent)
            Spacer()
        }
        .padding(.horizontal, 24)
    }

    private func warningText(settings: WorkbenchSettings) -> some View {
        Text(verbatim: settings.text(
            "忘れた場合はアプリの再インストールが必要です",
            "If you forget it, you will need to reinstall the app."
        ))
        .font(.footnote)
        .foregroundStyle(.secondary)
        .multilineTextAlignment(.center)
    }
}

// 現在のパスコードを確認してから処理を続けるための画面
struct PasscodeVerifyView: View {
    let title: String
    let onSuccess: () -> Void
    let onCancel: () -> Void

    var body: some View {
        WithPerceptionTracking {
            let settings = WorkbenchSettings.shared
            NavigationView {
                PasscodeEntryView(digits: settings.passcodeDigits, title: title) { code in
                    guard PasscodeStore.verify(code) else { return false }
                    onSuccess()
                    return true
                }
                .navigationTitle(settings.text("パスコード確認", "Verify Passcode"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(settings.text("キャンセル", "Cancel")) {
                            onCancel()
                        }
                    }
                }
            }
            .navigationViewStyle(.stack)
        }
    }
}