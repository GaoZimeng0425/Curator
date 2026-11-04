import AppKit
import UniformTypeIdentifiers

/// 分享扩展主控制器（NSExtensionPrincipalClass，W5 入口）。
/// DESIGN v5 ExtensionPopup 视觉语言：极简 320×140——标题 + 类型预览 + Capture；
/// 成功 ✓ 自动关；失败静态文本 + 系统按钮「打开 Curator」（NFR6.2 系统控件）。
/// 零队列、零缓存、零自动重试（BR3.8）：一次提交，一个结局，绝无后台滞留。
final class ShareViewController: NSViewController {
    /// 扩展进程组合根：生产接缝注入（现读目录 + 单次回环 POST）
    private lazy var submission = ShareSubmission(
        directoryReader: ShareSubmission.channelDirectoryReader(),
        submitter: ShareSubmission.loopbackSubmitter(
            directoryReader: ShareSubmission.channelDirectoryReader()
        )
    )

    private var payload: CapturePayload?

    private let titleLabel = NSTextField(labelWithString: "收录到 Curator")
    private let previewLabel = NSTextField(labelWithString: "识别分享内容…")
    /// 失败/成功的静态说明（labelWithString 不接受焦点，天然静态文案）
    private let statusLabel = NSTextField(labelWithString: "")
    private let captureButton = NSButton(title: "Capture", target: nil, action: nil)
    /// 失败专属动作：拉起主应用后即关扩展（用户手动重发，绝不自动重发）
    private let openCuratorButton = NSButton(title: "打开 Curator", target: nil, action: nil)

    override func loadView() {
        let container = NSView(frame: NSRect(x: 0, y: 0, width: 320, height: 140))
        for label in [titleLabel, previewLabel, statusLabel] {
            label.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(label)
        }
        for button in [captureButton, openCuratorButton] {
            button.translatesAutoresizingMaskIntoConstraints = false
            button.bezelStyle = .rounded
            container.addSubview(button)
        }
        openCuratorButton.isHidden = true
        openCuratorButton.controlSize = .small

        titleLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        previewLabel.font = .systemFont(ofSize: 12)
        previewLabel.textColor = .secondaryLabelColor
        statusLabel.font = .systemFont(ofSize: 12)

        captureButton.target = self
        captureButton.action = #selector(capture)
        captureButton.keyEquivalent = "\r"
        openCuratorButton.target = self
        openCuratorButton.action = #selector(openCurator)

        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: container.topAnchor, constant: 14),
            titleLabel.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 16),
            previewLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 6),
            previewLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            statusLabel.topAnchor.constraint(equalTo: previewLabel.bottomAnchor, constant: 6),
            statusLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            statusLabel.trailingAnchor.constraint(lessThanOrEqualTo: container.trailingAnchor, constant: -16),
            captureButton.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -16),
            captureButton.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -14),
            openCuratorButton.trailingAnchor.constraint(equalTo: captureButton.leadingAnchor, constant: -8),
            openCuratorButton.centerYAnchor.constraint(equalTo: captureButton.centerYAnchor),
        ])
        view = container
    }

    override func viewDidAppear() {
        super.viewDidAppear()
        guard payload == nil else { return }
        Task { @MainActor in
            await loadSharedItemPreview()
        }
    }

    // MARK: 分享项接收与类型预览（BR3.9 / T6）

    private func loadSharedItemPreview() async {
        let providers = ((extensionContext?.inputItems as? [NSExtensionItem]) ?? [])
            .compactMap(\.attachments)
            .flatMap(\.self)

        guard let converted = await ShareSubmission.payload(from: providers) else {
            presentFailure(.invalidItem)
            return
        }
        payload = converted
        // 类型预览仅展示（共源纯函数），最终以服务端识别为准——不预填 suggestedType
        let type = ShareSubmission.previewType(for: converted)
        previewLabel.stringValue = "\(type.title) · \(previewTitle(for: converted))"
        captureButton.isEnabled = true
    }

    private func previewTitle(for payload: CapturePayload) -> String {
        switch payload.source {
        case .url:
            URL(string: payload.value)?.host ?? payload.value
        case .imageData, .name:
            payload.value
        }
    }

    // MARK: 提交（单次，BR3.8）

    @objc
    private func capture() {
        guard let payload else { return }
        captureButton.isEnabled = false
        Task { @MainActor in
            let result = await submission.submit(payload: payload)
            switch result {
            case .captured:
                // 成功 ✓ 自动关（DESIGN v5）——没有任何后续 UI
                extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
            case let .failed(reason):
                presentFailure(reason)
            }
        }
    }

    // MARK: 失败呈现（Q1=A 即时失败 + 打开 Curator，NFR6.2 系统控件）

    private func presentFailure(_ reason: ShareFailureReason) {
        let presentation = ShareFailureMapping.presentation(for: reason)
        statusLabel.stringValue = presentation.message
        openCuratorButton.isHidden = !presentation.showsOpenCurator
        captureButton.isEnabled = false
    }

    /// 拉起主应用后关闭扩展：appex 内嵌于 Curator.app/Contents/PlugIns/，
    /// 上溯两级即主应用 bundle——由用户手动重发分享，扩展不自动重发（BR3.8）。
    @objc
    private func openCurator() {
        let appURL = Bundle.main.bundleURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let configuration = NSWorkspace.OpenConfiguration()
        NSWorkspace.shared.openApplication(at: appURL, configuration: configuration)
        extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
    }
}
