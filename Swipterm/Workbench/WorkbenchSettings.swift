import Foundation
import Perception
import SwiftUI

enum AppearanceMode: String, CaseIterable {
    case system
    case light
    case dark
}

enum LanguageMode: String, CaseIterable {
    case system
    case japanese
    case english
}

enum BrowserMode: String, CaseIterable {
    case external
    case inApp
}

@Perceptible
final class WorkbenchSettings {
    static let shared = WorkbenchSettings()

    var appearance: AppearanceMode {
        didSet { defaults.set(appearance.rawValue, forKey: "wb.appearance") }
    }
    var language: LanguageMode {
        didSet { defaults.set(language.rawValue, forKey: "wb.language") }
    }
    var browser: BrowserMode {
        didSet { defaults.set(browser.rawValue, forKey: "wb.browser") }
    }
    var showHiddenFiles: Bool {
        didSet { defaults.set(showHiddenFiles, forKey: "wb.showHiddenFiles") }
    }
    var passcodeEnabled: Bool {
        didSet { defaults.set(passcodeEnabled, forKey: "wb.passcodeEnabled") }
    }
    var passcodeDigits: Int {
        didSet { defaults.set(passcodeDigits, forKey: "wb.passcodeDigits") }
    }
    var googleCategoryPrefix: Bool {
        didSet { defaults.set(googleCategoryPrefix, forKey: "wb.googleCategoryPrefix") }
    }
    var sqlDialect: String {
        didSet { defaults.set(sqlDialect, forKey: "wb.sqlDialect") }
    }

    @PerceptionIgnored private let defaults = UserDefaults.standard

    private init() {
        appearance = AppearanceMode(rawValue: defaults.string(forKey: "wb.appearance") ?? "") ?? .system
        language = LanguageMode(rawValue: defaults.string(forKey: "wb.language") ?? "") ?? .system
        browser = BrowserMode(rawValue: defaults.string(forKey: "wb.browser") ?? "") ?? .external
        showHiddenFiles = defaults.bool(forKey: "wb.showHiddenFiles")
        passcodeEnabled = defaults.bool(forKey: "wb.passcodeEnabled")
        let digits = defaults.integer(forKey: "wb.passcodeDigits")
        passcodeDigits = (4 ... 6).contains(digits) ? digits : 6
        googleCategoryPrefix = defaults.object(forKey: "wb.googleCategoryPrefix") as? Bool ?? true
        sqlDialect = defaults.string(forKey: "wb.sqlDialect") ?? "sqlite"
    }

    var colorScheme: ColorScheme? {
        switch appearance {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }

    var locale: Locale? {
        switch language {
        case .system: nil
        case .japanese: Locale(identifier: "ja")
        case .english: Locale(identifier: "en")
        }
    }

    var isJapanese: Bool {
        switch language {
        case .japanese: true
        case .english: false
        case .system: Locale.current.identifier.hasPrefix("ja")
        }
    }

    func text(_ japanese: String, _ english: String) -> String {
        isJapanese ? japanese : english
    }

    nonisolated static func localizedText(_ japanese: String, _ english: String) -> String {
        let mode = LanguageMode(rawValue: UserDefaults.standard.string(forKey: "wb.language") ?? "") ?? .system
        let japanesePreferred: Bool
        switch mode {
        case .japanese: japanesePreferred = true
        case .english: japanesePreferred = false
        case .system: japanesePreferred = Locale.current.identifier.hasPrefix("ja")
        }
        return japanesePreferred ? japanese : english
    }
}