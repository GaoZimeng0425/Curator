import Foundation
import Observation

// MARK: - 收录编排（文件树版；替代 SwiftData 时代的 CaptureService）

//
// 零字段一键收下：识别 → 判重 →（url）抓元数据 → 写 _inbox（公众号文章例外：直接进「微信文章」，见 CaptureRouting）。
// 应用内不内置 AI；AI 归位经 MCP（见 Requirements §6），不走这里。

enum WikiCaptureOutcome {
    case created(WikiItem, degradedMetadata: Bool)
    case existing(WikiItem)
}

/// 收录编排端口（文件树时代）：通道/快捷收录只依赖此形状；实现=WikiCaptureService。
protocol WikiCaptureSubmitting {
    func submit(_ payload: CapturePayload) async throws -> WikiCaptureOutcome
}

@Observable
@MainActor
final class WikiCaptureService: WikiCaptureSubmitting {
    private let library: WikiLibrary
    private let fetcher: any MetadataFetching
    /// 通道来源：HTTP 通道（浏览器扩展/分享）按 .extension 记账，应用内按 .manual。
    let defaultSource: WikiSource
    /// App 内正文提取（离屏 WKWebView + 共享提取 bundle）：nil = 该实例不提取
    /// （HTTP 通道有 5s 预算，扩展自己带正文；MCP create 自带 body 入参）。
    private let articleExtractor: (any ArticleExtracting)?
    /// 落库后是否自动派后台提取任务（默认开）。单测注入 false 钉确定性：
    /// 提交路径不再等待/触发提取，回填经 enrichBody 直测。
    private let schedulesBackgroundExtraction: Bool
    /// 每条正在抓 / 上次没抓到的正文，按条目编号记；抓到了就清掉。只在内存里，重启即空
    private(set) var bodyFetches: [String: BodyFetchStatus] = [:]
    /// 已有正文的条目重新抓到了新的，等用户点头才换。只在内存里
    private(set) var pendingReplacements: [BodyReplacement] = []

    init(
        library: WikiLibrary,
        fetcher: any MetadataFetching,
        defaultSource: WikiSource = .manual,
        articleExtractor: (any ArticleExtracting)? = nil,
        schedulesBackgroundExtraction: Bool = true
    ) {
        self.library = library
        self.fetcher = fetcher
        self.defaultSource = defaultSource
        self.articleExtractor = articleExtractor
        self.schedulesBackgroundExtraction = schedulesBackgroundExtraction
    }

    func submit(_ payload: CapturePayload) async throws -> WikiCaptureOutcome {
        // 启动时先同步 GitHub 再读盘（最多 30 秒），这期间库还是空的，判重查不到任何东西：先读一次盘
        if !library.hasLoaded {
            library.refresh()
        }
        let type = CaptureTypeInference.infer(payload)
        // 判重用 canonicalKey——直接复用 WikiItem 的推导，避免两处实现分叉
        let keyItem = WikiItem(
            id: "",
            title: payload.source == .name ? payload.value : (payload.title ?? payload.value),
            url: payload.source == .url ? payload.value : nil,
            type: type
        )
        let id = WikiID.derive(from: keyItem.canonicalKey)

        if let existing = library.item(id: id) {
            return .existing(existing)
        }
        // 落库后的后台提取目标（2026-11-21 用户裁决：收录即收不等待，正文提取
        // 转为落库后异步回填）。此处只登记 URL，真正的派发在 create 之后。
        var pendingExtractionURL: URL?

        var item = WikiItem(
            id: id,
            title: payload.title?.trimmingCharacters(in: .whitespacesAndNewlines).nonEmpty
                ?? placeholderTitle(for: payload),
            url: payload.source == .url ? payload.value : nil,
            type: type,
            tags: payload.tags,
            created: .now,
            source: defaultSource,
            description: payload.purpose?.nonEmpty,
            cover: payload.cover?.nonEmpty,
            combo: payload.comboItems ?? [],
            note: payload.note ?? "",
            body: payload.body ?? ""
        )

        var degraded = false
        switch payload.source {
        case .url:
            if let url = URL(string: payload.value) {
                let merged = try await mergeURLMetadata(
                    url: url, payload: payload, item: &item, originalKey: keyItem.canonicalKey
                )
                if let existing = merged.existing {
                    return .existing(existing)
                }
                degraded = merged.degraded
                // App 内正文提取（只补空缺）：优先级 = 显式传入 > 元数据（GitHub README）
                // > 离屏提取。失败/超时/门控跳过都不影响落库，也不计入 degraded
                // （正文缺失的链接条目是合法形态）——提取转为落库后的异步回填。
                // 批量收录的元数据模式（skipBodyExtraction）不登记：正文留给「重新收集」。
                if !payload.skipBodyExtraction, item.body.isEmpty, ArticleExtractorLogic.shouldExtract(url) {
                    pendingExtractionURL = url
                }
            } else {
                degraded = true
            }
        case .imageData:
            if let bytes = payload.imageBytes, !bytes.isEmpty {
                item.image = try importImageBytes(bytes, id: id)
            } else {
                throw CaptureError.invalidImage
            }
        case .name:
            break // 技术栈：title-only，零网络
        }

        // 名称来源且调用方带了描述:补到 description
        if item.description == nil, let purpose = payload.purpose?.nonEmpty {
            item.description = purpose
        }

        // 上面抓元数据要等网络，等的时候同一个链接可能又收了一次，已经进库、甚至归位了：落盘前再查一遍。
        // 从这里到 create 之间没有等待，不会再被插队。
        // （2026-12-06 有 6 条就是这样各存了两份：早发的那次收录后写盘，又在「待整理」里留了一份）
        if let existing = library.item(id: item.id) {
            return .existing(existing)
        }

        // 落盘目的地（FR1.6 · 2026-11-23 编排裁定）：可选 destDir 直达（手机分享面板
        // 的目录选择，语义与 move 一致——FileStore 建目录/拒 `..`）；缺省 `_inbox/`
        // 与既有通道完全一致。判重命中（existing 提前返回）不改既有条目位置。
        // 缺省多一条规则（2026-12-02 用户裁决）：公众号文章直接进顶级目录「微信文章」、不进待整理；
        // 那个目录不在了就照旧进待整理，不替人重建（CaptureRouting）
        let saved = try library.create(item, preferredDirectory: CaptureRouting.destination(
            explicit: payload.destDir,
            url: item.url,
            weixinDirectoryExists: CaptureRouting.hasWeixinDirectory(under: library.root)
        ))
        // 正文提取 = 落库后的后台增强：不拖住 submit 返回（面板即收、toast 即显）。
        // 提取完成经 enrichBody patch 回填；条目其间被删/正文被手改时静默让位。
        if schedulesBackgroundExtraction, let url = pendingExtractionURL, articleExtractor != nil {
            let id = saved.id
            Task { await enrichBody(id: id, url: url) }
        }
        return .created(saved, degradedMetadata: degraded)
    }

    /// 落库后的正文回填：提取 → patch（只补空缺语义——body 已非空即让位，
    /// 标题只在仍是域名壳占位时才轮到提取标题）。失败不弹提示、不影响条目，
    /// 原因记进 bodyFetches，详情页看得到。
    /// 与 submit 登记处同款门控（B 站视频页跳过）：本方法可被单独调用，不赌调用方。
    func enrichBody(id: String, url: URL) async {
        guard let articleExtractor, articleExtractor.isExtractionEnabled,
              ArticleExtractorLogic.shouldExtract(url),
              !isFetchingBody(id: id),
              library.item(id: id)?.body.isEmpty == true else { return }
        bodyFetches[id] = .fetching(since: .now)
        let extraction = await articleExtractor.extract(url)
        // 等的时候这条可能被删了，或者正文已经被写上了（详情页「编辑」、agent 的 update）：有正文就让位
        guard let current = library.item(id: id), current.body.isEmpty else {
            bodyFetches[id] = nil
            return
        }
        guard let extraction else {
            bodyFetches[id] = .failed(.noArticle)
            return
        }
        // 标题只补空缺：现行标题还是 placeholder（域名壳）时才轮到提取标题
        let title = (current.title == url.host || current.title.isEmpty) ? extraction.title : nil
        do {
            _ = try library.patch(id: id, title: title, body: extraction.body)
            bodyFetches[id] = nil
        } catch {
            bodyFetches[id] = .failed(.saveFailed(error.localizedDescription))
        }
    }

    /// 这条此刻是不是正在抓正文
    func isFetchingBody(id: String) -> Bool {
        if case .fetching = bodyFetches[id] {
            return true
        }
        return false
    }

    /// 重新收集：对已在库的条目再走一遍收录（2026-11-27 用户追加「重新收集」——没正文
    /// 的条目补正文）。元数据只补空缺（域名壳标题 / 站点 / 描述 / 封面 / 作者 / 时长），
    /// 用户写过的字段一律不动。已有正文的也能重新抓（2026-12-26 用户：「已经有正文的可以重新拉取」）：
    /// 只换抓来的原文，摘要留着，换之前先问（confirmReplacement）；没抓到就不动。
    /// 返回 nil = 条目已不在库，或没有可重收的网页链接。
    /// 元数据抓取失败不算错（条目保留原样，正文照旧尝试）；只有落盘失败才抛。
    /// 进行中与没抓到的原因记进 bodyFetches；这条已经在抓就不另起一次。
    func recollect(id: String) async throws -> RecollectOutcome? {
        guard
            let current = library.item(id: id),
            let raw = current.url,
            let url = URL(string: raw),
            url.scheme == "http" || url.scheme == "https"
        else { return nil }
        guard !isFetchingBody(id: id) else { return .alreadyRunning }
        bodyFetches[id] = .fetching(since: .now)
        do {
            let result = try await fetchAndFill(current, rawURL: raw, url: url)
            bodyFetches[id] = result.failure.map(BodyFetchStatus.failed)
            return result.outcome
        } catch {
            bodyFetches[id] = .failed(.saveFailed(error.localizedDescription))
            throw error
        }
    }

    // MARK: 内部

    /// 重新收集的主体：抓网页 →（正文空才）离屏提取 → 合并落盘。failure 只在没拿到正文时有。
    private func fetchAndFill(
        _ current: WikiItem,
        rawURL: String,
        url: URL
    ) async throws -> (outcome: RecollectOutcome?, failure: BodyFetchFailure?) {
        let extractable = ArticleExtractorLogic.shouldExtract(url)
        let (metadata, fetchError) = await fetchMetadata(url)
        // GitHub / PH 这类条目的正文由抓取器成块给出（## README / ## Product Hunt 介绍）：
        // 抓到了就直接用，格式与首次收录一致；没抓到才走离屏提取。
        // 原文已经是这种区块的只能换成同一种区块，离屏提取给不出，不白等
        let fetchedBody = metadata?.body
        let block = BodySource.split(current.body).header ?? fetchedBody.flatMap(BodySource.header(of:))
        var extraction: ArticleExtraction?
        if fetchedBody == nil, block == nil, extractable, let articleExtractor {
            extraction = await articleExtractor.extract(url)
        }
        // 上面两次等待期间用户可能正在编辑这条：以最新盘面为准再合并，不覆盖刚写的内容
        guard var item = library.item(id: current.id) else { return (nil, nil) }
        fillBlanks(&item, with: metadata, url: url)
        var outcome: RecollectOutcome?
        if fillBodyIfEmpty(&item, fetchedBody: fetchedBody, extraction: extraction, rawURL: rawURL) {
            outcome = .bodyFilled
        } else if current.body.isEmpty, !item.body.isEmpty {
            outcome = .keptBody
        } else if !item.body.isEmpty, let fetched = fetchedBody ?? extraction?.body {
            outcome = refill(&item, with: fetched)
        }
        if item != library.item(id: current.id) {
            _ = try library.update(item)
        }

        if let outcome {
            return (outcome, nil)
        }
        guard extractable else { return (.notExtractable, nil) }
        if fetchError == nil, let block {
            return (.bodyUnavailable, .blockMissing(block.replacingOccurrences(of: "## ", with: "")))
        }
        return (.bodyUnavailable, BodyFetchFailure(
            fetchError: fetchError,
            extractionEnabled: block != nil || articleExtractor?.isExtractionEnabled ?? true
        ))
    }

    /// 已有正文的条目抓到了新的：只有摘要、没有原文的直接接上（没有东西会被换掉）；
    /// 要换掉原文的先记下来等用户点头。nil = 抓到的不能用。
    private func refill(_ item: inout WikiItem, with fetched: String) -> RecollectOutcome? {
        guard let merged = BodySource.merge(fetched, into: item.body) else { return nil }
        guard merged != item.body.trimmingCharacters(in: .whitespacesAndNewlines) else { return .unchanged }
        let replacement = BodyReplacement(item: item, fetched: fetched, merged: merged)
        guard replacement.oldLength > 0 else {
            item.body = merged
            return .bodyFilled
        }
        pendingReplacements = pendingReplacements.filter { $0.id != item.id } + [replacement]
        return .awaitingConfirmation
    }

    /// 用户点了「替换」。按此刻的正文重新合并：等的时候 agent 可能刚改过摘要。返回有没有真的换掉。
    func confirmReplacement(id: String) throws -> Bool {
        guard let replacement = pendingReplacements.first(where: { $0.id == id }) else { return false }
        discardReplacement(id: id)
        guard var item = library.item(id: id),
              let merged = BodySource.merge(replacement.fetched, into: item.body) else { return false }
        item.body = merged
        _ = try library.update(item)
        return true
    }

    func discardReplacement(id: String) {
        pendingReplacements.removeAll { $0.id == id }
    }

    /// 抓元数据，连同没抓到时的错误一起交回（错误只用来说明原因，不往外抛）
    private func fetchMetadata(_ url: URL) async -> (metadata: FetchedMetadata?, error: (any Error)?) {
        do {
            return try await (fetcher.fetch(url), nil)
        } catch {
            return (nil, error)
        }
    }

    /// 域名壳标题：收录时抓不到标题落的占位（URL 的 host；解析不出 host 时是整条链接）。
    nonisolated static func isPlaceholderTitle(_ title: String, rawURL: String) -> Bool {
        let placeholder = URL(string: rawURL)?.host ?? rawURL
        return title == placeholder || title.isEmpty
    }

    /// 重新收集的元数据合并：只补空缺——域名壳标题让位，站点 / 描述 / 封面 / 作者 /
    /// 时长缺了才填，favicon 落本地缓存（与 submit 同一处）。
    private func fillBlanks(_ item: inout WikiItem, with metadata: FetchedMetadata?, url: URL) {
        guard let metadata else { return }
        if Self.isPlaceholderTitle(item.title, rawURL: url.absoluteString), !metadata.title.isEmpty {
            item.title = metadata.title
        }
        item.site = item.site ?? metadata.siteName ?? url.host
        if item.description == nil {
            item.description = metadata.description
        }
        if item.cover == nil {
            item.cover = metadata.coverURL
        }
        if item.author == nil {
            item.author = metadata.ownerName
        }
        if item.duration == nil {
            item.duration = metadata.durationSeconds
        }
        let faviconHost = metadata.canonicalURL.flatMap(URL.init(string:))?.host ?? url.host
        if let faviconData = metadata.faviconData, let host = faviconHost {
            _ = LogoStore.shared.store(host: host, data: faviconData)
        }
    }

    /// 正文为空才落提取结果。标题优先级与收录一致（元数据 > 离屏提取）：
    /// 元数据没补上标题才轮到提取标题。返回是否真的补上了正文。
    private func fillBodyIfEmpty(
        _ item: inout WikiItem,
        fetchedBody: String?,
        extraction: ArticleExtraction?,
        rawURL: String
    ) -> Bool {
        guard item.body.isEmpty else { return false }
        // 抓取器成块给出的正文（GitHub 的 ## README / PH 的 ## Product Hunt 介绍）优先：与首次收录同一格式
        if let fetchedBody {
            item.body = fetchedBody
            return true
        }
        guard let extraction else { return false }
        item.body = extraction.body
        if Self.isPlaceholderTitle(item.title, rawURL: rawURL), let title = extraction.title {
            item.title = title
        }
        return true
    }

    /// `.url` 分支的元数据抓取与合并（从 submit 拆出控复杂度）：
    /// 抓取成功按「显式传入优先、接口只补空缺」合并进 item，B 站 canonical 命中
    /// 既有条目时经 existing 返回；抓取失败置 degraded（404/410 抛 pageNotFound 拒收）。
    private func mergeURLMetadata(
        url: URL,
        payload: CapturePayload,
        item: inout WikiItem,
        originalKey: String
    ) async throws -> (existing: WikiItem?, degraded: Bool) {
        do {
            let metadata = try await fetcher.fetch(url)
            // B 站 canonical 归一（BR3.1）：二段判重 + 新建条目 id/url 一律由 canonicalURL 派生。
            // canonicalURL 为 nil（非 B 站/短链失败/接口失败回落）时辅助方法零动作，
            // 既有单段判重行为原样保留（AC3.1.3/BR0.1）。
            if let existing = canonicalReroute(metadata, originalKey: originalKey, item: &item) {
                return (existing, false)
            }
            if payload.title?.nonEmpty == nil {
                item.title = metadata.title
            }
            item.site = metadata.siteName ?? url.host
            // og:description 只补空缺——扩展已带的不被覆盖
            if item.description == nil {
                item.description = metadata.description
            }
            // GitHub README 正文同样只补空缺——扩展/手动已带的不被覆盖
            if item.body.isEmpty, let body = metadata.body {
                item.body = body
            }
            // B 站补全字段同口径（AC2.1.4/BR2.2）：显式传入优先、接口只补空缺；
            // author/duration 无显式入口，恒为补全
            if item.cover == nil {
                item.cover = metadata.coverURL
            }
            if item.author == nil {
                item.author = metadata.ownerName
            }
            if item.duration == nil {
                item.duration = metadata.durationSeconds
            }
            // 抓到的 favicon 落本地缓存（Caches/Curator/logos，不进资料库树）——
            // B 站条目按 canonical 域名归档：条目 url=canonical，呈现层按它查图标
            let faviconHost = metadata.canonicalURL.flatMap(URL.init(string:))?.host ?? url.host
            if let faviconData = metadata.faviconData, let host = faviconHost {
                _ = LogoStore.shared.store(host: host, data: faviconData)
            }
            return (nil, false)
        } catch let error as MetadataFetchError {
            // 404/410 = 链接已死：报错拒收，不落「域名壳」条目
            if case let .httpStatus(code) = error, code == 404 || code == 410 {
                throw CaptureError.pageNotFound
            }
            if item.site == nil {
                item.site = url.host
            }
            return (nil, true)
        } catch {
            if item.site == nil {
                item.site = url.host
            }
            return (nil, true)
        }
    }

    /// BR3.1 canonical 二段判重与落盘派生（仅 B 站分支的 metadata 携带 canonicalURL）：
    /// - canonical 派生 key 与原始不同 → 以 canonical 重派生 id 再查一次库，命中返回既有条目
    ///   （AC3.1.1/3.1.2）；未命中则就地改写 item.id（两段皆新，新建 id 由 canonical 派生）；
    /// - 无论 key 是否相同，item.url 统一落 canonical——与第一段未来判重天然同键，
    ///   同视频经 b23/BV/av 收录派生同一 id（FR3.1/AC1.1.1）。
    /// 返回 nil = 无 canonical 或两段皆未命中，调用方继续既有合并/落盘。
    private func canonicalReroute(
        _ metadata: FetchedMetadata,
        originalKey: String,
        item: inout WikiItem
    ) -> WikiItem? {
        guard let canonical = metadata.canonicalURL?.nonEmpty else { return nil }
        let canonicalKey = URLNormalizer.key(canonical)
        if canonicalKey != originalKey {
            let canonicalID = WikiID.derive(from: canonicalKey)
            if let existing = library.item(id: canonicalID) {
                return existing
            }
            item.id = canonicalID
        }
        item.url = canonical
        return nil
    }

    private func placeholderTitle(for payload: CapturePayload) -> String {
        switch payload.source {
        case .url:
            URL(string: payload.value)?.host ?? payload.value
        case .name:
            payload.value
        case .imageData:
            payload.title?.nonEmpty ?? payload.value.nonEmpty ?? "未命名设计图"
        }
    }

    private func importImageBytes(_ bytes: Data, id: String) throws -> String {
        // 统一走 FileStore（原子写、白名单归一），避免两处图片落盘逻辑分叉
        let store = FileStore(root: library.root)
        return try store.importImageData(bytes, id: id, fileExtension: "png")
    }
}

private extension String {
    var nonEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
