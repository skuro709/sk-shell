import Perception
import SwiftUI
import UIKit

struct WorkbenchSheetView: View {
    let kind: WorkbenchKind
    let sessionManager: TerminalSessionManager
    let close: () -> Void

    var body: some View {
        WithPerceptionTracking {
            let canPaste = sessionManager.activeSession?.phase == .running
            Group {
                switch kind {
                case .files:
                    FileBrowserView(
                        paste: { sessionManager.activeSession?.pasteText($0) },
                        canPaste: canPaste,
                        runCommand: { sessionManager.activeSession?.pasteText($0) },
                        close: close
                    )
                case .cheatSheet:
                    CheatSheetView(
                        paste: { sessionManager.activeSession?.pasteText($0) },
                        canPaste: canPaste,
                        close: close
                    )
                case .snippets:
                    SnippetsView(
                        paste: { sessionManager.activeSession?.pasteText($0) },
                        canPaste: canPaste,
                        close: close
                    )
                }
            }
            .modifier(WorkbenchAppearanceModifier())
            .onAppear {
                UIApplication.shared.sendAction(
                    #selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil
                )
            }
        }
    }
}

struct WorkbenchSidebarSection: View {
    let onSelect: (WorkbenchKind) -> Void

    var body: some View {
        WithPerceptionTracking {
            let settings = WorkbenchSettings.shared
            VStack(alignment: .leading, spacing: 4) {
                Text(settings.text("作業台", "Workbench"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 12)
                    .padding(.top, 8)
                row(
                    kind: .files,
                    symbol: "folder",
                    title: settings.text("ファイル", "Files"),
                    subtitle: "Workspace · /workspace"
                )
                row(
                    kind: .cheatSheet,
                    symbol: "book",
                    title: settings.text("チートシート", "Cheat Sheet"),
                    subtitle: "Linux / Git / Docker / SQL"
                )
                row(
                    kind: .snippets,
                    symbol: "text.badge.plus",
                    title: settings.text("スニペット", "Snippets"),
                    subtitle: settings.text(
                        "自作コマンド · \(WorkbenchStore.shared.snippets.count)件",
                        "Your commands · \(WorkbenchStore.shared.snippets.count)"
                    )
                )
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
        }
    }

    private func row(kind: WorkbenchKind, symbol: String, title: String, subtitle: String) -> some View {
        Button {
            onSelect(kind)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .frame(width: 22)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .foregroundStyle(.primary)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct WorkbenchMenuItems: View {
    let onSelect: (WorkbenchKind) -> Void

    var body: some View {
        WithPerceptionTracking {
            let settings = WorkbenchSettings.shared
            Button {
                onSelect(.files)
            } label: {
                Label(settings.text("ファイル", "Files"), systemImage: "folder")
            }
            Button {
                onSelect(.cheatSheet)
            } label: {
                Label(settings.text("チートシート", "Cheat Sheet"), systemImage: "book")
            }
            Button {
                onSelect(.snippets)
            } label: {
                Label(settings.text("スニペット", "Snippets"), systemImage: "text.badge.plus")
            }
        }
    }
}