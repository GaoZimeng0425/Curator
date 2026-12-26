import AppKit
import SwiftUI

// MARK: GitHub 同步（规范 §4.5）：按情形只出该出的分组——没装工具 → 未登录 → 未关联 → 已关联

//
// 控件全是系统 Form 的那一套（开关 / LabeledContent / 按钮 / 下拉 / 输入框），说明进分组底注；
// 这里没有玻璃按钮，所以也不要在这个面板上设 tint。

struct GitHubSyncSettingsPane: View {
    @Environment(GitHubSyncCenter.self) private var sync
    @Environment(WikiLibrary.self) private var library
    @State private var repositoryInput = ""
    @State private var setupError: String?
    /// 正在做的那一项（按钮上的字）；nil = 没有在做
    @State private var settingUp: String?

    var body: some View {
        Form {
            switch sync.environment {
            case .unknown:
                ProgressView("正在检查…")
            case .missingGit:
                missingToolSection(
                    message: "同步需要 Xcode 命令行工具（里面的 git）。安装后重新打开设置即可使用。",
                    command: "xcode-select --install",
                    installPage: nil
                )
            case .missingGitHubCLI:
                missingToolSection(
                    message: "同步需要 GitHub CLI（gh），安装后重新打开设置即可使用。",
                    command: GitHubCLI.installCommand,
                    installPage: GitHubCLI.installPage
                )
            case .notLoggedIn:
                notLoggedInSection
            case .ready:
                readySections
            }
        }
        .formStyle(.grouped)
        .onChange(of: sync.suggestedRepository, initial: true) { _, suggested in
            // 还没输入过才预填。不能只在 onAppear 填一次：打开设置时环境探测可能还没跑完，
            // 「关联」分组是稍后才出现的，那时 onAppear 不会再触发，输入框就一直空着
            if repositoryInput.isEmpty {
                repositoryInput = suggested
            }
        }
    }

    // MARK: 前提不满足

    private func missingToolSection(message: String, command: String, installPage: URL?) -> some View {
        Section {
            Text(message)
                .foregroundStyle(Design.Palette.danger)
            HStack(spacing: Design.Spacing.sm) {
                Text(command)
                    .font(Design.Font.settingsCommand)
                    .textSelection(.enabled)
                Spacer(minLength: 0)
                Button("拷贝命令") { copy(command) }
                    .accessibilityIdentifier("settings-sync-copy-install")
                if let installPage {
                    Button("查看安装方法…") { NSWorkspace.shared.open(installPage) }
                        .accessibilityIdentifier("settings-sync-install-help")
                }
            }
        } footer: {
            SettingsFooter("在终端里运行这条命令安装；装好后重新打开设置即可使用。")
        }
    }

    private var notLoggedInSection: some View {
        Section {
            LabeledContent("GitHub 登录") {
                Text("未登录").foregroundStyle(Design.Palette.danger)
            }
            HStack(spacing: Design.Spacing.sm) {
                Text(GitHubCLI.loginCommand)
                    .font(Design.Font.settingsCommand)
                    .textSelection(.enabled)
                Spacer(minLength: 0)
                Button("拷贝命令") { copy(GitHubCLI.loginCommand) }
                    .accessibilityIdentifier("settings-sync-copy-login")
            }
        } footer: {
            SettingsFooter("在终端里运行上面这条命令登录 GitHub；登录后回到这里即可使用。")
        }
    }

    // MARK: 工具齐了

    @ViewBuilder
    private var readySections: some View {
        if sync.linkState == .linked {
            linkedSections
        } else {
            setupSections
        }
    }

    @ViewBuilder
    private var setupSections: some View {
        if case let .broken(reason) = sync.linkState {
            Section {
                Text(reason).foregroundStyle(Design.Palette.danger)
            } footer: {
                SettingsFooter("资料库目录和这里记的仓库对不上。确认后点下面的按钮按输入的仓库重新关联。")
            }
        }
        Section {
            LabeledContent("仓库") {
                TextField("拥有者/仓库名", text: $repositoryInput)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 280)
                    .accessibilityIdentifier("settings-sync-repository-field")
            }
            if sync.isLibraryEmpty {
                actionButton("从仓库克隆", identifier: "settings-sync-clone") {
                    try await sync.clone(repository: repositoryInput)
                }
            } else {
                actionButton("关联这个仓库", identifier: "settings-sync-link") {
                    try await sync.link(repository: repositoryInput)
                }
                actionButton("新建私有仓库", identifier: "settings-sync-create") {
                    try await sync.createPrivateRepository(named: repositoryInput)
                }
            }
            if let settingUp {
                LabeledContent("状态") { busyText("正在\(settingUp)…") }
                    .accessibilityIdentifier("settings-sync-setting-up")
            }
            if let setupError {
                Text(setupError)
                    .foregroundStyle(Design.Palette.danger)
                    .accessibilityIdentifier("settings-sync-setup-error")
            }
        } header: {
            Text(sync.isLibraryEmpty ? "从仓库克隆到资料库" : "关联仓库")
        } footer: {
            SettingsFooter(
                sync.isLibraryEmpty
                    ? "资料库是空的：填 GitHub 上已有的仓库，把它克隆到资料库目录。"
                    : "「关联这个仓库」不动资料库里的文件：之后的一轮同步把本地改动与远端改动按文件合并，改了同一处才提示冲突。「新建私有仓库」建的是空的私有仓库，建好后把本地内容推上去。"
            )
        }
    }

    @ViewBuilder
    private var linkedSections: some View {
        Section {
            Toggle("自动同步", isOn: Binding(get: { sync.settings.enabled }, set: { sync.setEnabled($0) }))
                .accessibilityIdentifier("settings-sync-enabled")
        } footer: {
            SettingsFooter("启动时先拉取再读库；之后按下面的间隔拉取，App 每次写完资料库 10 秒后自动提交并推送。关掉后只剩「立即同步」。")
        }
        Section {
            LabeledContent("仓库") {
                if let url = sync.repositoryWebURL {
                    Link(sync.settings.repository, destination: url)
                } else {
                    Text(sync.settings.repository)
                }
            }
            LabeledContent("分支") {
                Text(sync.settings.branch)
            }
            Picker("拉取间隔", selection: Binding(get: { sync.settings.pullIntervalMinutes }, set: { sync.setPullInterval(minutes: $0) })) {
                ForEach(SyncSettings.intervalChoices, id: \.self) { minutes in
                    Text("\(minutes) 分钟").tag(minutes)
                }
            }
            .accessibilityIdentifier("settings-sync-interval")
        } footer: {
            SettingsFooter("仓库与分支在关联时定下，不在这里切换。")
        }
        statusSection
        Section {
            HStack(spacing: Design.Spacing.sm) {
                Spacer(minLength: 0)
                Button("解除关联", role: .destructive) { sync.unlink() }
                    .accessibilityIdentifier("settings-sync-unlink")
            }
        } footer: {
            SettingsFooter("只清掉这里记的仓库与分支并关掉自动同步；.git、远端、文件都不动。")
        }
    }

    private var statusSection: some View {
        Section {
            LabeledContent("状态") {
                if case .syncing = sync.phase {
                    busyText("同步中…")
                } else {
                    Text(sync.statusLine)
                        .foregroundStyle(sync.lastError == nil ? Color.primary : Design.Palette.danger)
                        .accessibilityIdentifier("settings-sync-status")
                }
            }
            if case let .conflict(files) = sync.phase {
                ForEach(files, id: \.self) { file in
                    Text(file)
                        .font(Design.Font.settingsCommand)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                HStack(spacing: Design.Spacing.sm) {
                    Spacer(minLength: 0)
                    Button("在终端打开") { openTerminal() }
                        .accessibilityIdentifier("settings-sync-open-terminal")
                }
            }
            HStack(spacing: Design.Spacing.sm) {
                Spacer(minLength: 0)
                Button("立即同步") {
                    Task { await sync.performSync(trigger: .manual) }
                }
                .disabled(sync.isBusy)
                .accessibilityIdentifier("settings-sync-now")
            }
        } header: {
            Text("状态")
        } footer: {
            SettingsFooter("冲突时资料库会回到这一轮之前的样子，什么都不丢；在终端里解决后点一次「立即同步」。")
        }
    }

    private func busyText(_ text: String) -> some View {
        HStack(spacing: Design.Spacing.xs) {
            ProgressView().controlSize(.small)
            Text(text)
        }
    }

    // MARK: 动作

    private func actionButton(
        _ title: String,
        identifier: String,
        operation: @escaping @MainActor () async throws -> Void
    ) -> some View {
        Button(title) {
            Task { await runSetup(title, operation) }
        }
        .disabled(settingUp != nil || repositoryInput.trimmingCharacters(in: .whitespaces).isEmpty)
        .accessibilityIdentifier(identifier)
    }

    @MainActor
    private func runSetup(_ title: String, _ operation: @MainActor () async throws -> Void) async {
        settingUp = title
        setupError = nil
        defer { settingUp = nil }
        do {
            try await operation()
        } catch {
            setupError = SyncSetupError.message(for: error)
        }
    }

    private func openTerminal() {
        let terminal = URL(fileURLWithPath: "/System/Applications/Utilities/Terminal.app")
        NSWorkspace.shared.open([library.root], withApplicationAt: terminal, configuration: NSWorkspace.OpenConfiguration())
    }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}
