import GhosttyTerminal
import Perception
import SwiftUI
import UIKit

struct TerminalSidebarView: View {
    let sessionManager: TerminalSessionManager
    let showsHideButton: () -> Bool
    let onHideSidebar: () -> Void
    let onSelectSession: () -> Void
    let onManageShortcuts: () -> Void
    let onOpenSettings: () -> Void
    let onWorkbenchPresentedChanged: (Bool) -> Void

    @State private var workbenchKind: WorkbenchKind?
    @State private var panel: SidebarPanel?

    private enum SidebarPanel: Identifiable {
        case network
        case usb
        case mount

        var id: String {
            switch self {
            case .network: "network"
            case .usb: "usb"
            case .mount: "mount"
            }
        }
    }

    var body: some View {
        WithPerceptionTracking {
            let theme = sessionManager.activeSession?.extras.backgroundColor
            let newSessionMenu = NewSessionMenu(
                sessionManager: sessionManager,
                onAdd: onSelectSession,
                onManageShortcuts: onManageShortcuts
            )
            let content = VStack(spacing: 0) {
                sessionList
                Divider()
                WorkbenchSidebarSection { kind in
                    workbenchKind = kind
                }
                Divider()
                bottomIcons
            }
            .fullScreenCover(item: $workbenchKind) { kind in
                WorkbenchSheetView(kind: kind, sessionManager: sessionManager) {
                    workbenchKind = nil
                    onSelectSession()
                }
                .onAppear { onWorkbenchPresentedChanged(true) }
                .onDisappear { onWorkbenchPresentedChanged(false) }
            }
            .sheet(item: $panel) { panel in
                Group {
                    switch panel {
                    case .network:
                        NetworkPanel(monitor: sessionManager.services.system.network)
                    case .usb:
                        USBPanel(monitor: sessionManager.services.system.usb)
                    case .mount:
                        MountPanel()
                            .environment(sessionManager.services.hostMounts)
                    }
                }
                .modifier(WorkbenchAppearanceModifier())
            }
            .onReceive(NotificationCenter.default.publisher(for: .workbenchLockWillEngage)) { _ in
                workbenchKind = nil
                panel = nil
            }
            .background {
                (theme.map(Color.init) ?? Color(uiColor: .secondarySystemBackground))
                    .ignoresSafeArea()
            }
            .modifier(ThemeColorSchemeModifier(colorScheme: theme?.colorScheme))
            .navigationBarTitleDisplayMode(.inline)
            if #available(iOS 26.0, *) {
                content
                    .navigationTitle(Text(verbatim: AppConfig.appName))
                    .toolbar {
                        ToolbarItem(placement: .navigationBarTrailing) {
                            newSessionMenu
                        }
                    }
            } else {
                let showsHide = showsHideButton()
                content
                    .navigationTitle(showsHide ? Text(verbatim: "") : Text(verbatim: AppConfig.appName))
                    .toolbar {
                        ToolbarItemGroup(placement: .navigationBarLeading) {
                            if showsHide {
                                sidebarTitle
                            }
                        }
                        ToolbarItem(placement: .navigationBarTrailing) {
                            HStack(spacing: 12) {
                                newSessionMenu
                                if showsHide {
                                    Button(action: onHideSidebar) {
                                        ToolbarSymbolLabel(title: "Close", symbol: "sidebar.leading")
                                    }
                                    .toolbarSymbolTint()
                                }
                            }
                            .modifier(PlainToolbarControlsModifier())
                        }
                    }
            }
        }
    }

    private var bottomIcons: some View {
        let system = sessionManager.services.system
        return HStack(spacing: 4) {
            Menu {
                Button(action: system.shutDown) {
                    Label("Poweroff", systemImage: "power")
                }
                Button {
                    system.restart()
                } label: {
                    Label("Reboot", systemImage: "arrow.clockwise")
                }
            } label: {
                Image(systemName: "power")
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Power")
            Spacer()
            Button {
                panel = .network
            } label: {
                Image(systemName: "globe")
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Network")
            Button {
                panel = .usb
            } label: {
                Image(systemName: "cable.connector")
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("USB")
            Button {
                panel = .mount
            } label: {
                Image(systemName: "folder")
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Mount")
            Spacer()
            Button(action: onOpenSettings) {
                Image(systemName: "gearshape")
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Settings")
        }
        .font(.body)
        .foregroundStyle(.primary)
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
    }

    private var sidebarTitle: some View {
        Text(verbatim: AppConfig.appName)
            .font(.headline)
            .foregroundStyle(.primary)
    }

    private var sessionList: some View {
        ScrollView {
            ReorderableSessionStack(sessionManager: sessionManager, axis: .vertical, spacing: 4) { session in
                WithPerceptionTracking {
                    TerminalSidebarRow(
                        session: session,
                        isSelected: session.id == sessionManager.activeSessionID,
                        onSelect: {
                            sessionManager.activeSessionID = session.id
                            onSelectSession()
                        },
                        onClose: {
                            sessionManager.closeSession(id: session.id)
                        }
                    )
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
    }
}

struct NewSessionMenu: View {
    let sessionManager: TerminalSessionManager
    let onAdd: () -> Void
    let onManageShortcuts: () -> Void

    var body: some View {
        Menu {
            Section {
                NewSessionMenuItems(sessionManager: sessionManager, onAdd: onAdd)
            }
            Section {
                Button(action: onManageShortcuts) {
                    Label("Manage Shortcuts", systemImage: "slider.horizontal.3")
                }
            }
        } label: {
            ToolbarSymbolLabel(title: "New Session", symbol: "plus")
        }
        .toolbarSymbolTint()
    }
}

struct NewSessionMenuItems: View {
    let sessionManager: TerminalSessionManager
    let onAdd: () -> Void

    var body: some View {
        WithPerceptionTracking {
            Button {
                sessionManager.addSession()
                onAdd()
            } label: {
                Label("New Terminal", systemImage: "plus")
            }
            ForEach(sessionManager.services.settings.shortcuts) { shortcut in
                Button {
                    sessionManager.addSession(shortcut: shortcut)
                    onAdd()
                } label: {
                    Label {
                        Text(verbatim: shortcut.name)
                    } icon: {
                        Image(systemName: shortcut.symbolName)
                    }
                }
            }
        }
    }
}

/// Toolbar button chrome pads each control; drop it so controls grouped in one item are spaced only by their stack.
private struct PlainToolbarControlsModifier: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 16.0, *) {
            content
                .menuStyle(.button)
                .buttonStyle(.plain)
        } else {
            content.buttonStyle(.plain)
        }
    }
}

private struct ThemeColorSchemeModifier: ViewModifier {
    let colorScheme: ColorScheme?

    func body(content: Content) -> some View {
        if let colorScheme {
            if #available(iOS 16.0, *) {
                content
                    .environment(\.colorScheme, colorScheme)
                    .toolbarColorScheme(colorScheme, for: .navigationBar)
            } else {
                content.environment(\.colorScheme, colorScheme)
            }
        } else {
            content
        }
    }
}

private struct TerminalSidebarRow: View {
    let session: TerminalSession
    let isSelected: Bool
    let onSelect: () -> Void
    let onClose: () -> Void

    var body: some View {
        WithPerceptionTracking {
            HStack(spacing: 4) {
                Button(action: onSelect) {
                    Text(session.title)
                        .font(.body.weight(isSelected ? .medium : .regular))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.leading, 12)
                        .padding(.vertical, 10)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 32, height: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.trailing, 4)
                .accessibilityLabel(Text("Close Session"))
            }
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.primary.opacity(0.11))
                }
            }
            .drawingGroup()
            .contentShape(.dragPreview, RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }
}