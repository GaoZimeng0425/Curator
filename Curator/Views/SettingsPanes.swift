import AppKit
import SwiftUI

// MARK: - 设置各分类的表单（系统 Form + .grouped；说明一律进分组底注）

// MARK: 外观

struct AppearanceSettingsPane: View {
    @AppStorage("design.density") private var densityRaw = Design.Density.regular.rawValue

    private var densityBinding: Binding<Design.Density> {
        Binding(
            get: { Design.Density.resolve(densityRaw) },
            set: { densityRaw = $0.rawValue }
        )
    }

    var body: some View {
        Form {
            Section {
                Picker("列表密度", selection: densityBinding) {
                    ForEach(Design.Density.allCases, id: \.self) { density in
                        Text(density.title).tag(density)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("settings-density-picker")
            } footer: {
                SettingsFooter("控制列表行高与侧栏节奏，立即生效。")
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: 资料库

struct LibrarySettingsPane: View {
    @Environment(WikiLibrary.self) private var library

    var body: some View {
        Form {
            Section {
                LabeledContent("目录") {
                    Text(library.root.path)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .textSelection(.enabled)
                        .help(library.root.path)
                }
                HStack(spacing: Design.Spacing.sm) {
                    Spacer(minLength: 0)
                    Button("在访达中显示") {
                        NSWorkspace.shared.activateFileViewerSelecting([library.root])
                    }
                    .accessibilityIdentifier("settings-reveal-root")
                    Button("更改…") { chooseWikiRoot() }
                        .accessibilityIdentifier("settings-change-root")
                }
            } footer: {
                SettingsFooter("Markdown 文件树是事实来源；移动文件、归位都在这里生效。")
            }
        }
        .formStyle(.grouped)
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

// MARK: 收录

struct CaptureSettingsPane: View {
    @Environment(GlobalHotkeyCenter.self) private var hotkeyCenter

    private var hotkeyPreferenceBinding: Binding<HotkeyPreference> {
        Binding(
            get: { hotkeyCenter.preference },
            set: { preference in
                _ = hotkeyCenter.updatePreference(preference)
            }
        )
    }

    var body: some View {
        Form {
            Section {
                Picker("全局热键", selection: hotkeyPreferenceBinding) {
                    ForEach(HotkeyPreference.presets, id: \.self) { preset in
                        Text(preset.displayTitle).tag(preset)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("settings-hotkey-picker")
            } footer: {
                SettingsFooter("在任何应用里按下，浮出收录面板；收完仍停在当前应用。")
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: MCP

struct MCPSettingsPane: View {
    @State private var copiedCommand = false
    @State private var copyResetTask: Task<Void, Never>?

    var body: some View {
        Form {
            Section {
                // 命令是要贴进终端的代码：只这一处用等宽字（正常字号），可选中
                Text(mcpCommand)
                    .font(Design.Font.settingsCommand)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("settings-mcp-command")
                HStack {
                    Spacer(minLength: 0)
                    Button(copiedCommand ? "已拷贝" : "拷贝命令") { copyMCPCommand() }
                        .accessibilityIdentifier("settings-copy-mcp-command")
                }
            } header: {
                Text("在 Claude Code 里注册 Curator")
            } footer: {
                SettingsFooter("命令里已带当前应用的绝对路径。agent 的读写都交给运行中的 Curator 处理。")
            }
        }
        .formStyle(.grouped)
        .onDisappear { copyResetTask?.cancel() }
    }

    private var mcpCommand: String {
        let exe = Bundle.main.executableURL?.path ?? "/Applications/Curator.app/Contents/MacOS/Curator"
        return "claude mcp add curator -- \(exe) --mcp"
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
}

// MARK: - 分组底注（系统次级灰；与「系统设置」的说明文字同一写法）

private struct SettingsFooter: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}
