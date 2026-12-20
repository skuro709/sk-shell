import Foundation

struct WorkbenchLink: Identifiable {
    let id: String
    let title: String
    let subtitleJA: String
    let subtitleEN: String
    let urlString: String
    let symbolName: String
}

enum AppConfig {
    static let appName = "sk-shell"
    static let subtitle = "Linux workspace for iOS"

    static let userRepositoryURLString = "https://github.com/skuro709/sk-shell"
    static let discordURLString = "https://discord.gg/35RZfzwgn9"

    static let originalLinks: [WorkbenchLink] = [
        WorkbenchLink(
            id: "swipterm",
            title: "Swipterm",
            subtitleJA: "本家リポジトリ",
            subtitleEN: "Upstream repository",
            urlString: "https://github.com/swipt-automation/Swipterm",
            symbolName: "terminal"
        ),
        WorkbenchLink(
            id: "swiptermkit",
            title: "SwiptermKit",
            subtitleJA: "本家のLinuxエンジン",
            subtitleEN: "Upstream Linux engine",
            urlString: "https://github.com/swipt-automation/SwiptermKit",
            symbolName: "cpu"
        ),
    ]

    static let userRepositoryLink = WorkbenchLink(
        id: "sk-shell",
        title: "sk-shell",
        subtitleJA: "このアプリのリポジトリ（非公式リミックス版）",
        subtitleEN: "Repository of this app (unofficial remix)",
        urlString: userRepositoryURLString,
        symbolName: "hammer"
    )

    static let referenceLinks: [WorkbenchLink] = [
        WorkbenchLink(
            id: "ghostty",
            title: "Ghostty",
            subtitleJA: "ターミナルエミュレータ",
            subtitleEN: "Terminal emulator",
            urlString: "https://ghostty.org",
            symbolName: "terminal.fill"
        ),
    ]

    static let supportLinks: [WorkbenchLink] = [
        WorkbenchLink(
            id: "discord",
            title: "Discord",
            subtitleJA: "要望・不具合の報告",
            subtitleEN: "Requests and bug reports",
            urlString: discordURLString,
            symbolName: "bubble.left.and.bubble.right"
        ),
        // 要望・不具合ページの項目はここへ追加する
    ]
}

enum WorkbenchKind: String, Identifiable {
    case files
    case cheatSheet
    case snippets

    var id: String { rawValue }
}