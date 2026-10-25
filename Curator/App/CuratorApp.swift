import SwiftUI

@main
struct CuratorApp: App {
    @State private var library = LibraryStore()
    @State private var userStates = UserStateStore()
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup("Curator", id: "main") {
            MainSplitView()
                .environment(library)
                .environment(userStates)
                .environment(model)
                .tint(Design.accent)
                .frame(minWidth: 1080, minHeight: 660)
                .task {
                    // 首帧布局完成后再扫描:0→435 的数据注入若落在侧栏 NSTableView
                    // 初始布局期,会触发 AppKit 重入断言(启动即崩,实测)
                    try? await Task.sleep(for: .milliseconds(150))
                    library.scan()
                    library.startWatching()
                    handleLaunchArguments()
                }
        }
        .defaultSize(width: 1200, height: 740)
        .commands {
            CommandMenu("审阅") {
                let hasSelection = model.selectedKey != nil
                ForEach(Array(ProjectStatus.triageOrder.enumerated()), id: \.element) { index, status in
                    Button(status.rawValue) {
                        model.triage(.status(status), library: library, states: userStates)
                    }
                    .keyboardShortcut(Self.triageShortcut(index), modifiers: .command)
                    .disabled(!hasSelection)
                }
                Divider()
                Button("重新扫描") {
                    library.scan()
                }
                .keyboardShortcut("r", modifiers: .command)
            }
        }
        Settings {
            SettingsView()
                .environment(library)
                .tint(Design.accent)
        }
    }

    private static func triageShortcut(_ index: Int) -> KeyEquivalent {
        KeyEquivalent(Character("\(index + 1)"))
    }

    /// 启动自检参数:--curator-dump-stats 打印解析统计;--curator-autoquit 随后退出。
    private func handleLaunchArguments() {
        let arguments = CommandLine.arguments
        if arguments.contains("--curator-dump-stats") {
            print(library.summaryDescription)
        }
        if arguments.contains("--curator-autoquit") {
            Task {
                try? await Task.sleep(for: .seconds(2))
                exit(0)
            }
        }
    }
}
