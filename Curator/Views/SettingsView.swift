import AppKit
import SwiftUI

// MARK: - 设置（「系统设置」式：左侧栏分类 + 右侧系统分组表单）

//
// 2026-11-16 用户裁决（方案 A）：左右布局。骨架全交给系统——
// 侧栏是系统 sidebar List（选中胶囊 / 失焦变灰 / ↑↓），右侧是 Form + .grouped，
// 深浅色、行距、对齐、分组底注都由系统负责；视觉只在侧栏行内容上自定（与主界面侧栏共用
// SidebarRowLabel：低饱和小图标、9pt 图文间距）。各分类的表单住在 SettingsPanes.swift
// 与 GitHubSyncSettingsPane.swift。

struct SettingsView: View {
    @State private var pane: SettingsPane = .appearance

    var body: some View {
        NavigationSplitView {
            List(SettingsPane.allCases, selection: selection) { pane in
                SidebarRowLabel(title: pane.title, symbol: pane.symbol, tint: pane.tint)
                    .tag(pane)
                    .accessibilityIdentifier("settings-pane-\(pane.rawValue)")
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(Design.Metrics.settingsSidebarWidth)
            // 设置窗口不需要「收起侧栏」按钮：分类常驻
            .toolbar(removing: .sidebarToggle)
        } detail: {
            detail
                .navigationTitle(pane.title)
        }
        .frame(
            minWidth: Design.Metrics.settingsMinWidth,
            idealWidth: Design.Metrics.settingsMinWidth,
            minHeight: Design.Metrics.settingsMinHeight,
            idealHeight: Design.Metrics.settingsMinHeight
        )
    }

    /// 侧栏选中永远有值：点到空白处（nil）忽略
    private var selection: Binding<SettingsPane?> {
        Binding(
            get: { pane },
            set: { newValue in
                if let newValue {
                    pane = newValue
                }
            }
        )
    }

    @ViewBuilder
    private var detail: some View {
        switch pane {
        case .appearance: AppearanceSettingsPane()
        case .library: LibrarySettingsPane()
        case .githubSync: GitHubSyncSettingsPane()
        case .capture: CaptureSettingsPane()
        case .mcp: MCPSettingsPane()
        case .remoteRead: RemoteReadSettingsPane()
        }
    }
}

// MARK: 分类

enum SettingsPane: String, CaseIterable, Identifiable {
    case appearance, library, githubSync, capture, mcp, remoteRead

    var id: String {
        rawValue
    }

    var title: String {
        switch self {
        case .appearance: "外观"
        case .library: "资料库"
        case .githubSync: "GitHub 同步"
        case .capture: "收录"
        case .mcp: "MCP"
        case .remoteRead: "远程访问"
        }
    }

    var symbol: String {
        switch self {
        case .appearance: "circle.lefthalf.filled"
        case .library: "folder"
        case .githubSync: "arrow.triangle.2.circlepath"
        case .capture: "tray.and.arrow.down"
        case .mcp: "terminal"
        case .remoteRead: "iphone.gen3"
        }
    }

    /// 低饱和、与琥珀同明度档（同主界面侧栏）
    var tint: Color {
        switch self {
        case .appearance: Design.Palette.scopeAll
        case .library: Design.Palette.scopeInbox
        case .githubSync: Design.Palette.statusTried
        case .capture: Design.Palette.accent
        case .mcp: Design.Palette.statusAbandoned
        case .remoteRead: Design.Palette.accent
        }
    }
}
