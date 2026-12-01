import Foundation

// MARK: - 共享收录请求管线（FR1.7 · 261122-android-share-capture）

/// multipart 收体完成后的处理链，回环 `/capture` 与手机写面 `POST /api/v1/capture`
/// 共用——收录编排（类型识别/判重/元数据/落盘）只此一份，两个写面只差准入与端口
/// （FR1.7 复用不重写）：
/// 定形（400 bad-payload）→ 载荷搬运 → 可选 destDir 校验（400 bad-request）→
/// 5s 预算提交（200 {outcome,item} / 500 server-error）。
/// 引擎只交来「已喂完体的解析器 + 回写闭包」，本类型不碰任何 socket 细节。
@MainActor
enum CaptureRequestPipeline {
    /// 单请求 5s 硬预算（BR3.6）：两个写面同值同语义——超期取消回 500，
    /// 取消不保证赶在 upsert 前，「收 500 但已入库」是合法终态（NFR2）。
    static let requestBudgetSeconds: TimeInterval = 5

    static func orchestrate(
        parser: MultipartParser,
        submitter: any WikiCaptureSubmitting,
        logger: any CaptureLogging,
        respond: @escaping @Sendable (Int, Data) -> Void
    ) async {
        let multipart: CaptureMultipart
        do {
            multipart = try parser.finish()
        } catch {
            respond(400, HTTPResponses.badRequestBody)
            return
        }
        // BR3.10 暂存键的消费点（u7 C2 增补落地，Q2=A）：扩展的 body/title/favicon
        // 自此进入 C2 载荷——u3 的暂存停靠站不变，编排只做一次显式搬运
        var payload = multipart.payload
        payload.imageBytes = multipart.imageBytes
        payload.body = multipart.body
        payload.title = multipart.title
        payload.favicon = multipart.favicon

        // 可选 destDir（FR1.6 · 2026-11-23 编排裁定）：目录语义与 move 逐字一致
        // （WikiSlug.sanitizedDirectory：拒 `..`/`.` 段；不存在则由 FileStore 创建
        // ——唯一建目录口子）。回环通道从不携带该字段（nil = 落 `_inbox/`），
        // 此分支对回环面零触达——「行为逐字节不变」的保证来源。
        if let destDir = payload.destDir, WikiSlug.sanitizedDirectory(destDir) == nil {
            respond(400, RemoteReadResponses.badRequestBody)
            return
        }

        do {
            let outcome = try await submitWithBudget(payload, submitter: submitter)
            respond(200, Self.outcomeBody(outcome))
        } catch {
            // 500 同因两路：预算超期与 C2 异常——都留痕不吞错（BR3.6/C4 增补）
            logger.recordFailure("capture 请求处理", error: error)
            respond(500, HTTPResponses.serverErrorBody)
        }
    }

    // MARK: 5s 预算竞速（自 CaptureServer 原样迁入——语义零改动）

    /// 一次性抬运箱：把「MainActor 隔离的 C2 转接」送进竞速子任务。
    /// @unchecked Sendable 的数据竞争证明：箱内两值只在 run() 里消费，
    /// 而 run() 是 @MainActor——子任务调用即 hop 回主隔离域串行执行，
    /// 创建点（MainActor）到消费点（MainActor）之间无并发访问。
    private struct TransferBox: @unchecked Sendable {
        let submitter: any WikiCaptureSubmitting
        let payload: CapturePayload

        @MainActor
        func run() async throws -> WikiCaptureOutcome? {
            try await submitter.submit(payload)
        }
    }

    private static func submitWithBudget(
        _ payload: CapturePayload,
        submitter: any WikiCaptureSubmitting
    ) async throws -> WikiCaptureOutcome {
        let box = TransferBox(submitter: submitter, payload: payload)
        return try await withThrowingTaskGroup(of: WikiCaptureOutcome?.self) { group in
            group.addTask {
                try await box.run()
            }
            group.addTask {
                try? await Task.sleep(for: .seconds(Self.requestBudgetSeconds))
                return nil
            }
            // 双层可选：外层 nil=无孩子完成（不可能，两条臂都必返回），
            // 内层 nil=计时臂先到=预算超期
            let firstFinished = try await group.next() ?? nil
            group.cancelAll()
            guard let winner = firstFinished else {
                throw CaptureError.internalFailure("5s 预算超期")
            }
            return winner
        }
    }

    /// 200 wire 体：{outcome, item}（C4 冻结形状；item 为消费面所需的最小字段集）。
    /// 两个写面共用同一份字节——手机写面响应与回环 `/capture` 同形（FR1.3/NFR4）。
    /// `item.id` = 库里那条的编号（8 位小写 hex）：手机端收藏完要用它直接打开那条的详情（2026-11-29 加，纯新增键）。
    static func outcomeBody(_ outcome: WikiCaptureOutcome) -> Data {
        let outcomeName: String
        let item: WikiItem
        switch outcome {
        case let .created(created, _):
            outcomeName = "created"
            item = created
        case let .existing(existing):
            outcomeName = "existing"
            item = existing
        }
        let itemObject: [String: Any] = [
            "id": item.id,
            "canonicalKey": item.canonicalKey,
            "type": item.type.rawValue,
            "title": item.title,
            "url": item.url ?? "",
        ]
        let body: [String: Any] = ["outcome": outcomeName, "item": itemObject]
        return (try? JSONSerialization.data(withJSONObject: body)) ?? Data()
    }
}
