import SwiftUI

struct SettingsView: View {
    @Environment(LibraryStore.self) private var library

    var body: some View {
        Form {
            LabeledContent("手册根目录") {
                HStack {
                    Text(library.rootURL.path)
                        .font(.system(size: 11, design: .monospaced))
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .foregroundStyle(.secondary)
                        .help(library.rootURL.path)
                    Button("选择…") { chooseRoot() }
                    Button("恢复默认") {
                        library.rootURL = URL(fileURLWithPath: LibraryStore.defaultRootPath)
                    }
                }
            }
            LabeledContent("数据说明") {
                Text("应用只读解析 handbook/、android-handbook/、producthunt-handbook/ 三本日报;状态、收藏、笔记存在应用自己的库里。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            LabeledContent("最近扫描") {
                if let at = library.lastScanAt {
                    Text(at.formatted(date: .abbreviated, time: .standard))
                        .font(.caption)
                } else {
                    Text("未扫描").font(.caption).foregroundStyle(.secondary)
                }
            }
            if !library.diagnostics.isEmpty {
                LabeledContent("诊断") {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(library.diagnostics, id: \.self) { line in
                            Text("· " + line)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 560, height: 340)
    }

    private func chooseRoot() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = false
        panel.message = "选择三本手册所在的根目录(含 handbook/ 等子目录)"
        if panel.runModal() == .OK, let url = panel.url {
            library.rootURL = url
        }
    }
}
