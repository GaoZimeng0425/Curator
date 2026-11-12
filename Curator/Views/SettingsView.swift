import AppKit
import SwiftUI

// MARK: - 设置（资料库目录 / 密度 / 热键 / MCP 注册命令）

//
// 自定义竖向分组，不用系统 Form：强制暗色与主界面同一套令牌。
// 分组标题是句式标题（14/600），组内行以发丝线分隔，不套卡片。

struct SettingsView: View {
    @Environment(WikiLibrary.self) private var library
    @Environment(GlobalHotkeyCenter.self) private var hotkeyCenter
    @AppStorage("design.density") private var densityRaw = Design.Density.regular.rawValue

    @State private var copiedCommand = false
    @State private var copyResetTask: Task<Void, Never>?

    private var densityBinding: Binding<Design.Density> {
        Binding(
            get: { Design.Density.resolve(densityRaw) },
            set: { densityRaw = $0.rawValue }
        )
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Design.Spacing.xl) {
                appearanceSection
                librarySection
                hotkeySection
                mcpSection
            }
            .padding(Design.Spacing.xl)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.never)
        .frame(width: Design.Metrics.settingsWidth, height: Design.Metrics.settingsHeight)
        .background(Design.Palette.background)
        .preferredColorScheme(.dark)
        .onDisappear { copyResetTask?.cancel() }
    }

    // MARK: 外观

    private var appearanceSection: some View {
        section("外观") {
            HStack(spacing: Design.Spacing.md) {
                VStack(alignment: .leading, spacing: Design.Spacing.xs) {
                    Text("列表密度")
                        .font(Design.Font.body)
                        .foregroundStyle(Design.Palette.ink)
                    Text("控制列表行高与侧栏节奏，立即生效。")
                        .font(Design.Font.caption)
                        .foregroundStyle(Design.Palette.inkTertiary)
                }
                Spacer(minLength: Design.Spacing.md)
                Picker("列表密度", selection: densityBinding) {
                    ForEach(Design.Density.allCases, id: \.self) { density in
                        Text(density.title).tag(density)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: Design.Metrics.settingsControlWidth)
                .labelsHidden()
                .accessibilityIdentifier("settings-density-picker")
            }
        }
    }

    // MARK: 资料库

    private var librarySection: some View {
        section("资料库") {
            VStack(alignment: .leading, spacing: Design.Spacing.sm) {
                Text("目录")
                    .font(Design.Font.body)
                    .foregroundStyle(Design.Palette.ink)
                Text(library.root.path)
                    .font(Design.Font.monoCaption)
                    .foregroundStyle(Design.Palette.inkSecondary)
                    .textSelection(.enabled)
                    .lineLimit(2)
                    .truncationMode(.middle)
                Text("Markdown 文件树是事实来源；移动文件、归位都在这里生效。")
                    .font(Design.Font.caption)
                    .foregroundStyle(Design.Palette.inkTertiary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: Design.Spacing.sm) {
                    Button("在访达中显示") {
                        NSWorkspace.shared.activateFileViewerSelecting([library.root])
                    }
                    .buttonStyle(Design.SecondaryButtonStyle())
                    .accessibilityIdentifier("settings-reveal-root")

                    Button("更改…") { chooseWikiRoot() }
                        .buttonStyle(Design.QuietButtonStyle())
                        .accessibilityIdentifier("settings-change-root")
                    Spacer(minLength: 0)
                }
                .padding(.top, Design.Spacing.xs)
            }
        }
    }

    // MARK: 收录

    private var hotkeySection: some View {
        section("收录") {
            HStack(spacing: Design.Spacing.md) {
                VStack(alignment: .leading, spacing: Design.Spacing.xs) {
                    Text("全局热键")
                        .font(Design.Font.body)
                        .foregroundStyle(Design.Palette.ink)
                    Text("在任何应用里唤起 Curator 并打开收录浮层。")
                        .font(Design.Font.caption)
                        .foregroundStyle(Design.Palette.inkTertiary)
                }
                Spacer(minLength: Design.Spacing.md)
                Picker("全局热键", selection: hotkeyPreferenceBinding) {
                    ForEach(HotkeyPreference.presets, id: \.self) { preset in
                        Text(preset.displayTitle).tag(preset)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: Design.Metrics.settingsControlWidth)
                .labelsHidden()
                .accessibilityIdentifier("settings-hotkey-picker")
            }
        }
    }

    // MARK: MCP

    private var mcpSection: some View {
        section("MCP（给 agent 整理用）") {
            VStack(alignment: .leading, spacing: Design.Spacing.sm) {
                Text("在 Claude Code 里注册 Curator：")
                    .font(Design.Font.caption)
                    .foregroundStyle(Design.Palette.inkTertiary)

                Text(mcpCommand)
                    .font(Design.Font.code)
                    .foregroundStyle(Design.Palette.ink)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: Design.Metrics.settingsCodeMinHeight, alignment: .leading)
                    .padding(Design.Metrics.settingsCodePadding)
                    .background(
                        RoundedRectangle(cornerRadius: Design.Radius.md, style: .continuous)
                            .fill(Design.Palette.raised)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: Design.Radius.md, style: .continuous)
                            .stroke(Design.Palette.hairline, lineWidth: Design.Metrics.hairlineWidth)
                    )
                    .accessibilityIdentifier("settings-mcp-command")

                HStack(spacing: Design.Spacing.sm) {
                    Button(copiedCommand ? "已拷贝" : "拷贝命令") { copyMCPCommand() }
                        .buttonStyle(Design.SecondaryButtonStyle())
                        .frame(minWidth: Design.Metrics.settingsButtonWidth)
                        .accessibilityIdentifier("settings-copy-mcp-command")
                    Text("命令里已带当前 app 的绝对路径。")
                        .font(Design.Font.caption)
                        .foregroundStyle(Design.Palette.inkTertiary)
                    Spacer(minLength: 0)
                }
                .padding(.top, Design.Spacing.xs)
            }
        }
    }

    // MARK: 分组骨架

    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: Design.Spacing.sm) {
            Text(title)
                .font(Design.Font.sectionTitle)
                .foregroundStyle(Design.Palette.ink)
            VStack(alignment: .leading, spacing: 0) {
                content()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, Design.Spacing.md)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(Design.Palette.hairline)
                    .frame(height: Design.Metrics.hairlineWidth)
            }
        }
    }

    // MARK: 数据 / 动作

    private var mcpCommand: String {
        let exe = Bundle.main.executableURL?.path ?? "/Applications/Curator.app/Contents/MacOS/Curator"
        return "claude mcp add curator -- \(exe) --mcp"
    }

    private var hotkeyPreferenceBinding: Binding<HotkeyPreference> {
        Binding(
            get: { hotkeyCenter.preference },
            set: { preference in
                _ = hotkeyCenter.updatePreference(preference)
            }
        )
    }

    private func copyMCPCommand() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(mcpCommand, forType: .string)
        copiedCommand = true
        copyResetTask?.cancel()
        copyResetTask = Task {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            copiedCommand = false
        }
    }

    private func chooseWikiRoot() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "选择资料库目录"
        panel.directoryURL = library.root
        guard panel.runModal() == .OK, let url = panel.url else { return }
        library.changeRoot(url)
    }
}
