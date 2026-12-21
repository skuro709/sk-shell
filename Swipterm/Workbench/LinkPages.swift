import Perception
import SwiftUI

// URLは表示せず、タイトルと説明だけの固定カードとして並べる
private struct WorkbenchLinkRow: View {
    let link: WorkbenchLink

    @State private var browserItem: BrowserURLItem?

    var body: some View {
        WithPerceptionTracking {
            let settings = WorkbenchSettings.shared
            Button {
                LinkOpener.open(link.urlString) { browserItem = $0 }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: link.symbolName)
                        .font(.body)
                        .foregroundStyle(Color.accentColor)
                        .frame(width: 32, height: 32)
                        .background(Color.accentColor.opacity(0.12))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: link.title)
                            .foregroundStyle(.primary)
                        Text(verbatim: settings.isJapanese ? link.subtitleJA : link.subtitleEN)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "arrow.up.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .sheet(item: $browserItem) { item in
                InAppBrowserView(url: item.url)
                    .modifier(WorkbenchAppearanceModifier())
            }
        }
    }
}

struct RepositoryPageView: View {
    var body: some View {
        WithPerceptionTracking {
            let settings = WorkbenchSettings.shared
            List {
                Section {
                    ForEach(AppConfig.originalLinks) { link in
                        WorkbenchLinkRow(link: link)
                    }
                } header: {
                    Text(verbatim: settings.text("本家", "Original"))
                }
                Section {
                    WorkbenchLinkRow(link: AppConfig.userRepositoryLink)
                } header: {
                    Text(verbatim: settings.text("このアプリ", "This App"))
                }
                Section {
                    ForEach(AppConfig.referenceLinks) { link in
                        WorkbenchLinkRow(link: link)
                    }
                } header: {
                    Text(verbatim: settings.text("参考", "Reference"))
                }
            }
            .navigationTitle(settings.text("リポジトリ", "Repository"))
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

struct SupportPageView: View {
    var body: some View {
        WithPerceptionTracking {
            let settings = WorkbenchSettings.shared
            List {
                Section {
                    ForEach(AppConfig.supportLinks) { link in
                        WorkbenchLinkRow(link: link)
                    }
                } header: {
                    Text(verbatim: settings.text("要望・不具合", "Requests & Bug Reports"))
                }
            }
            .navigationTitle(settings.text("要望・不具合", "Requests & Bug Reports"))
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

struct LicensePageView: View {
    var body: some View {
        WithPerceptionTracking {
            let settings = WorkbenchSettings.shared
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    section(
                        title: settings.text("このアプリについて", "About This App"),
                        body: """
                        \(AppConfig.appName) is an unofficial remix of Swipterm. \
                        It is not affiliated with or endorsed by the Swipterm project.

                        \(settings.text(
                            "このアプリはSwiptermの非公式リミックス版です。本家プロジェクトとは関係ありません。",
                            "This app is an unofficial remix of Swipterm and is not affiliated with the original project."
                        ))
                        """
                    )
                    section(
                        title: settings.text("ライセンス", "License"),
                        body: """
                        \(AppConfig.appName) is free software: you can redistribute it and/or \
                        modify it under the terms of the GNU General Public License as published \
                        by the Free Software Foundation, either version 3 of the License, or \
                        (at your option) any later version.

                        This program is distributed in the hope that it will be useful, but \
                        WITHOUT ANY WARRANTY; without even the implied warranty of \
                        MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

                        If you redistribute this app or a modified version of it, you must make \
                        the corresponding source code available under the same license.

                        \(settings.text(
                            "全文はリポジトリのLICENSEファイルをご覧ください。",
                            "See the LICENSE file in the repository for the full text."
                        ))
                        """
                    )
                    section(
                        title: settings.text("クレジット", "Credits"),
                        body: """
                        Based on Swipterm and SwiptermKit, the upstream Linux engine for iOS. \
                        The terminal emulator is based on Ghostty.

                        \(settings.text(
                            "本家Swipterm・SwiptermKitと、ターミナルエミュレータGhosttyの開発者に感謝します。各コンポーネントのライセンスはリポジトリをご覧ください。",
                            "Thanks to the developers of Swipterm, SwiptermKit, and Ghostty. See the repository for the license of each component."
                        ))
                        """
                    )
                }
                .padding()
            }
            .navigationTitle(settings.text("ライセンス", "License"))
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func section(title: String, body: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: title)
                .font(.headline)
            Text(verbatim: body)
                .font(.body)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}