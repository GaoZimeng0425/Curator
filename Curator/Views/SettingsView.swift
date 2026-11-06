import AppKit
import SwiftUI

// MARK: - 设置（精简：资料库目录 / 热键 / MCP 注册命令）

struct SettingsView: View {
    @Environment(WikiLibrary.self) private var library
    @Environment(GlobalHotkeyCenter.self) private var hotkeyCenter
    @AppStorage("design.density") private var densityRaw = Design.Density.regular.rawValue

    private var densityBinding: Binding<Design.Density> {
        Binding(
            get: { Design.Density.resolve(densityRaw) },
            set: { densityRaw = $0.rawValue }
        )
    }

    var body: some View {
        Form {
            Section("外观") {
                LabeledContent("列表密度") {
                    Picker("列表密度", selection: densityBinding) {
                        ForEach(Design.Density.allCases, id: \.self) { density in
                            Text(density.title).tag(density)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 160)
                    .labelsHidden()
                    .accessibilityIdentifier("settings-density-picker")
                }
            }

            Section("资料库") {
                LabeledContent("目录") {
                    Text(library.root.path)
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                }
                LabeledContent {
                    HStack {
                        Button("在访达中显示") {
                            NSWorkspace.shared.activateFileViewerSelecting([library.root])
                        }
                        Button("更改…") { chooseWikiRoot() }
                    }
                } label: {
                    Text("Markdown 文件树是事实来源；移动文件、归位都在这里生效")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section("收录") {
                LabeledContent("全局热键") {
                    Picker("全局热键", selection: hotkeyPreferenceBinding) {
                        ForEach(HotkeyPreference.presets, id: \.self) { preset in
                            Text(preset.displayTitle).tag(preset)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 200)
                    .labelsHidden()
                    .accessibilityIdentifier("settings-hotkey-picker")
                }
            }

            Section("MCP（给 agent 整理用）") {
                VStack(alignment: .leading, spacing: 6) {
                    Text("在 Claude Code 里注册 Curator：")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(mcpCommand)
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(.quinary, in: RoundedRectangle(cornerRadius: 6))
                    Button("拷贝命令") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(mcpCommand, forType: .string)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 560, height: 480)
    }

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
