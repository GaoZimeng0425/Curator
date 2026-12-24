import AppKit
import ApplicationServices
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
    @Environment(GitHubMirror.self) private var githubMirror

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
            githubSection
            if githubMirror.isSwitchedOn {
                githubStatusSection
            }
        }
        .formStyle(.grouped)
    }

    // MARK: GitHub 同步（2026-12-07 用户：「我希望能把我本地收藏都同步到 github 上」）

    /// 开关：一打开就验证登录、建私有仓库、推第一次；没接成开关弹回关，原因留在下面
    private var githubSection: some View {
        Section {
            Toggle("同步到 GitHub", isOn: Binding(
                get: { githubMirror.isSwitchedOn },
                set: { on in Task { await githubMirror.setEnabled(on) } }
            ))
            .accessibilityIdentifier("settings-github-sync-toggle")
            // 连接的那一两秒里不许再拨：拨回去再拨回来会被「正在连接」挡掉，开关就停在关了
            .disabled(githubMirror.phase == .connecting)

            if let error = githubMirror.lastError {
                Text(error)
                    .font(.callout)
                    .foregroundStyle(Design.Palette.danger)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("settings-github-sync-error")
            }
        } footer: {
            SettingsFooter("把资料库（目录、条目、Wiki 页）和来源快照推到你的 GitHub 私有仓库。改动停下后自动推送；GitHub 上只是镜像，不拉回。")
        }
    }

    private var githubStatusSection: some View {
        Section {
            if let url = githubMirror.repositoryURL {
                LabeledContent("仓库") {
                    Link(githubMirror.repositoryLabel ?? url.absoluteString, destination: url)
                }
            }
            LabeledContent("状态") {
                Text(githubStatusText)
                    .accessibilityIdentifier("settings-github-sync-status")
            }
            HStack(spacing: Design.Spacing.sm) {
                Spacer(minLength: 0)
                Button("立即同步") { Task { await githubMirror.syncNow() } }
                    .disabled(!githubMirror.canSyncNow)
                    .accessibilityIdentifier("settings-github-sync-now")
            }
        } header: {
            Text("GitHub 同步")
        } footer: {
            SettingsFooter("第一次打开会在你的 GitHub 上新建私有仓库 \(GitHubMirror.repositoryName)（已有同名的就沿用）。登录用的是本机 gh，令牌不会存盘。")
        }
    }

    private var githubStatusText: String {
        let synced = githubMirror.lastSyncedAt.map { "上次同步 \(GitHubMirror.timestamp($0))" }
        return switch githubMirror.phase {
        case .connecting: "正在连接 GitHub…"
        case .syncing: "正在推送…"
        case .pending: synced.map { "有改动，稍后自动推送（\($0)）" } ?? "有改动，稍后自动推送"
        case .failed: synced.map { "\($0)，之后的没推成功" } ?? "还没推送成功过"
        case .idle: synced ?? "还没有推送过"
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

// MARK: 收录

struct CaptureSettingsPane: View {
    @Environment(GlobalHotkeyCenter.self) private var hotkeyCenter
    /// 辅助功能授权态：面板出现时读一次（系统设置里改完回来会重新走 body）
    @State private var accessibilityTrusted = AXIsProcessTrusted()

    private var hotkeyPreferenceBinding: Binding<HotkeyPreference> {
        Binding(
            get: { hotkeyCenter.preference },
            set: { preference in
                _ = hotkeyCenter.updatePreference(preference)
            }
        )
    }

    /// 提取开关没存过 = 默认开：不能直接用 @AppStorage（缺省 false），手接 Binding
    private var articleExtractionBinding: Binding<Bool> {
        Binding(
            get: { ArticleExtractorLogic.extractionEnabled() },
            set: { UserDefaults.standard.set($0, forKey: ArticleExtractorLogic.enabledDefaultsKey) }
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
            Section {
                Toggle("收录链接时提取正文", isOn: articleExtractionBinding)
                    .accessibilityIdentifier("settings-article-extraction")
            } footer: {
                SettingsFooter("应用内收录链接时后台离屏加载页面，提取正文 markdown——与浏览器扩展同一提取引擎。")
            }
            Section {
                LabeledContent("辅助功能权限") {
                    if accessibilityTrusted {
                        Text("已开启")
                    } else {
                        Text("未开启").foregroundStyle(Design.Palette.danger)
                    }
                }
                if !accessibilityTrusted {
                    HStack {
                        Spacer(minLength: 0)
                        Button("打开系统设置…") {
                            NSWorkspace.shared.open(
                                URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
                            )
                        }
                        .accessibilityIdentifier("settings-open-accessibility")
                    }
                }
            } footer: {
                SettingsFooter("热键预填当前网页需要「辅助功能」权限（读取前台浏览器地址）；首次走 AppleScript 兜底时还会按浏览器弹一次「自动化」授权。")
            }
        }
        .formStyle(.grouped)
        .onAppear { accessibilityTrusted = AXIsProcessTrusted() }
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

// MARK: 远程访问（扫码配对 + 可开关的监听；FR1.4/FR8 前置，261122-android-share-capture 起涵盖浏览 / 收录 / 移动；连接方式 2026-12-19 起可选 Tailscale / 飞连——方案照 remotesync：每台设备各选一种网，接收端按来源地址准入）

struct RemoteReadSettingsPane: View {
    @Environment(RemoteReadServer.self) private var server
    /// 开关持久化口径：未存过 = 默认关（远程访问面不随启动默认暴露）
    @AppStorage("remoteRead.enabled") private var enabled = false
    /// 连接方式：未存过 = Tailscale（与 remotesync 同一缺省）
    @AppStorage(RemoteReadConnectionMode.defaultsKey) private var modeRaw = RemoteReadConnectionMode.tailscale.rawValue

    var body: some View {
        Form {
            Section {
                Toggle("允许远程访问", isOn: enabledBinding)
                    .accessibilityIdentifier("settings-remote-read-toggle")
            } footer: {
                SettingsFooter("向手机/pad 开放浏览、分享收录与移动归位（同一 token）；走哪种网络由下面的「连接方式」定。关闭即停止监听，不影响本机收录。")
            }

            if enabled {
                networkSection
                statusSection
                if server.isRunning, server.advertisedHost != nil {
                    qrSection
                }
                tokenSection
            }
        }
        .formStyle(.grouped)
        // 这种网此刻有没有地址是会变的（Tailscale / 飞连连上或断开）：设置页开着时每 3 秒重算一次，
        // 地址行与二维码跟着出没
        .task(id: enabled) {
            guard enabled else { return }
            while !Task.isCancelled {
                server.refreshAddress()
                try? await Task.sleep(for: .seconds(3))
            }
        }
    }

    /// 开关 → 服务生命周期（绑定面可在设置中开关）。
    private var enabledBinding: Binding<Bool> {
        Binding(
            get: { enabled },
            set: { newValue in
                enabled = newValue
                if newValue {
                    _ = server.start()
                } else {
                    server.stop()
                }
            }
        )
    }

    /// 连接方式（2026-12-19）：这台 Mac 用哪种网络见手机，每台设备各选各的。换了立刻生效——
    /// 准入与地址都是现读的，监听不用重启。控件同「列表密度」「全局热键」：系统分段 Picker
    private var networkSection: some View {
        Section {
            Picker("连接方式", selection: modeBinding) {
                ForEach(RemoteReadConnectionMode.allCases, id: \.self) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("settings-remote-read-network-picker")
        } header: {
            Text("网络")
        } footer: {
            SettingsFooter(
                "Tailscale：只接受 Tailscale 网络里的连接，手机与这台 Mac 登录同一个 Tailscale 网络即可。"
                    + "飞连：只接受私网地址的连接，两台设备都连着飞连、或者在同一个局域网里就能用；"
                    + "同一个局域网里直连时不加密。换过来以后手机要重新扫码。"
            )
        }
    }

    private var modeBinding: Binding<RemoteReadConnectionMode> {
        Binding(
            get: { RemoteReadConnectionMode.fromStored(modeRaw) },
            set: { mode in
                modeRaw = mode.rawValue
                server.refreshAddress()
            }
        )
    }

    /// 运行态与地址（NFR3：状态可见、原因可读）。地址是这台 Mac 在当前连接方式下对外报的那个，
    /// 二维码里放的也是它；那种网此刻没连上时说的是链路给的原因
    private var statusSection: some View {
        Section {
            if server.isRunning {
                if let host = server.advertisedHost {
                    LabeledContent("这台 Mac 的地址") {
                        Text("http://\(host):\(server.runningPort ?? 0)")
                            .font(Design.Font.settingsCommand)
                            .textSelection(.enabled)
                    }
                } else {
                    LabeledContent("状态") {
                        Text(server.link.noAddressReason).foregroundStyle(Design.Palette.danger)
                    }
                    if server.mode == .tailscale {
                        HStack {
                            Spacer(minLength: 0)
                            Link("了解 Tailscale…", destination: URL(string: "https://tailscale.com")!)
                        }
                    }
                }
            } else if let reason = server.lastDegradedReason {
                LabeledContent("状态") {
                    Text(reason).foregroundStyle(Design.Palette.danger)
                }
            } else {
                LabeledContent("状态") { Text("未运行") }
            }
        } header: {
            Text("服务状态")
        } footer: {
            SettingsFooter(server.link.admissionNote)
        }
    }

    /// 配对二维码（FR1.4）：载荷 {v, host, port, token}——Android 端扫码即完成配置；
    /// 读写两端共用同一 token，一次配对即获得浏览 / 收录 / 移动全部能力。
    private var qrSection: some View {
        Section {
            if let image = qrCGImage {
                Image(image, scale: 1, label: Text("配对二维码"))
                    .interpolation(.none)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxWidth: 240)
                    .accessibilityIdentifier("settings-remote-read-qr")
            } else {
                Text("二维码生成失败").foregroundStyle(Design.Palette.danger)
            }
        } header: {
            Text("手机配对")
        } footer: {
            SettingsFooter("在 Android 端 Curator Reader 里扫码即可连接；二维码包含访问 token，请勿截图外传。Mac 的地址变了要重新扫一次（飞连每次重连都会换地址）。")
        }
    }

    private var qrCGImage: CGImage? {
        guard
            let host = server.advertisedHost,
            let port = server.runningPort,
            let token = server.pairingToken
        else { return nil }
        return RemoteReadPairing.qrImage(
            payload: RemoteReadPairing.payload(host: host, port: port, token: token)
        )
    }

    /// token 管理（FR1.4）：再生成即吊销旧值——已配对的设备需重新扫码。
    private var tokenSection: some View {
        Section {
            LabeledContent("访问 token") {
                Text(server.pairingToken ?? "未生成")
                    .font(Design.Font.settingsCommand)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
            }
            HStack {
                Spacer(minLength: 0)
                Button("再生成（吊销旧 token）") {
                    _ = server.refreshToken()
                }
                .accessibilityIdentifier("settings-remote-read-regenerate")
            }
        } footer: {
            SettingsFooter("再生成后旧 token 立即失效；正在使用的设备会显示连接被拒，重新扫码即可。")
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
