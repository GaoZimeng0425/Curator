import SwiftUI

// MARK: - B 站扫码登录（原生二维码；登录走 passport 接口，不走 WebView）

//
// 流程：申请二维码 → 画出来 → 每秒轮询 → 登录成功就收起并刷新 B 站目录的清单。
// 二维码约 180 秒过期，过期后可刷新。2026-11-28 用户：「扫描为什么是一个 webview? 不是有接口吗?」——
// 此前是内嵌 B 站网页登录页的 WKWebView。入口在侧栏「B 站」目录（未登录时整栏出「登录 B 站…」）。

struct BilibiliLoginSheet: View {
    @Environment(SourceBrowser.self) private var browser
    @Environment(\.dismiss) private var dismiss
    @State private var phase: Phase = .loading
    @State private var ticket: BilibiliQRLogin.Ticket?

    private enum Phase: Equatable {
        case loading
        case waiting
        case scanned
        case expired
        case failed(String)
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: Design.Metrics.captureHeaderSpacing) {
                Text("登录 B 站")
                    .font(Design.Font.sheetTitle)
                    .foregroundStyle(Design.Palette.ink)
                Text("用 B 站 App 扫一扫。登录后 Curator 才能读你的稍后再看和收藏夹。")
                    .font(Design.Font.caption)
                    .foregroundStyle(Design.Palette.inkSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Design.Spacing.xl)
            .padding(.top, Design.Spacing.lg)

            qrCode
                .padding(.top, Design.Spacing.xl)
            status
                .padding(.horizontal, Design.Spacing.xl)
                .padding(.top, Design.Spacing.lg)

            Spacer(minLength: Design.Spacing.xl)

            HStack(spacing: Design.Spacing.md) {
                Text("登录态只保存在这台 Mac 的 Curator 里。")
                    .font(Design.Font.caption)
                    .foregroundStyle(Design.Palette.inkSecondary)
                Spacer(minLength: Design.Spacing.md)
                Design.GlassButton("取消") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("wiki-bilibili-login-cancel")
            }
            .padding(.horizontal, Design.Spacing.xl)
            .padding(.vertical, Design.Spacing.lg)
        }
        .frame(width: Design.Metrics.bilibiliLoginWidth)
        .task { await run() }
        .accessibilityIdentifier("wiki-bilibili-login")
    }

    /// 二维码垫一块白底（深色下也要黑码白底才扫得出）；扫码后压暗一档，表示等手机上确认
    @ViewBuilder
    private var qrCode: some View {
        switch phase {
        case .loading:
            ProgressView()
                .controlSize(.large)
                .frame(width: Design.Metrics.bilibiliQRCodeSize, height: Design.Metrics.bilibiliQRCodeSize)
        case .waiting, .scanned:
            if let ticket {
                QRCodeImage(content: ticket.url)
                    .padding(Design.Metrics.bilibiliQRCodePadding)
                    .background(
                        RoundedRectangle(cornerRadius: Design.Radius.lg, style: .continuous)
                            .fill(.white)
                    )
                    .opacity(phase == .scanned ? Design.Metrics.bilibiliLoginScannedOpacity : 1)
                    .accessibilityLabel("B 站登录二维码")
            }
        case .expired, .failed:
            Color.clear
                .frame(width: Design.Metrics.bilibiliQRCodeSize, height: Design.Metrics.bilibiliQRCodeSize)
        }
    }

    @ViewBuilder
    private var status: some View {
        switch phase {
        case .loading:
            statusText("正在获取二维码…")
        case .waiting:
            statusText("等待扫码")
        case .scanned:
            statusText("已扫码，请在手机上确认")
        case .expired:
            statusText("二维码已过期")
            Design.GlassButton("刷新") { Task { await run() } }
                .accessibilityIdentifier("wiki-bilibili-login-refresh")
        case let .failed(message):
            Text(message)
                .font(Design.Font.caption)
                .foregroundStyle(Design.Palette.danger)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Design.GlassButton("重试") { Task { await run() } }
                .accessibilityIdentifier("wiki-bilibili-login-retry")
        }
    }

    private func statusText(_ text: String) -> some View {
        Text(text)
            .font(Design.Font.caption)
            .foregroundStyle(Design.Palette.inkSecondary)
    }

    private func run() async {
        phase = .loading
        ticket = nil
        do {
            let newTicket = try await browser.bilibiliSession.requestQRLogin()
            ticket = newTicket
            phase = .waiting
            try await poll(newTicket)
        } catch is CancellationError {
            return
        } catch {
            // 关掉对话框会取消轮询，不算失败
            if Task.isCancelled {
                return
            }
            phase = .failed(SourceMessage.describe(error))
        }
    }

    private func poll(_ ticket: BilibiliQRLogin.Ticket) async throws {
        while !Task.isCancelled {
            switch try await browser.bilibiliSession.poll(ticket) {
            case .waiting:
                break
            case .scanned:
                phase = .scanned
            case .expired:
                phase = .expired
                return
            case .loggedIn:
                _ = await browser.recheckBilibiliLogin()
                dismiss()
                return
            }
            try? await Task.sleep(for: .seconds(Design.Metrics.bilibiliLoginPollSeconds))
        }
    }
}
