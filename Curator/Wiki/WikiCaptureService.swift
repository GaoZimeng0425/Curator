import Foundation
import Observation

// MARK: - 收录编排（文件树版；替代 SwiftData 时代的 CaptureService）

//
// 零字段一键收下：识别 → 判重 →（url）抓元数据 → 写 _inbox。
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
                if item.body.isEmpty, ArticleExtractorLogic.shouldExtract(url) {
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

        // 落盘目的地（FR1.6 · 2026-11-23 编排裁定）：可选 destDir 直达（手机分享面板
        // 的目录选择，语义与 move 一致——FileStore 建目录/拒 `..`）；缺省 `_inbox/`
        // 与既有通道完全一致。判重命中（existing 提前返回）不改既有条目位置。
        let saved = try library.create(item, preferredDirectory: payload.destDir ?? "_inbox")
        // 正文提取 = 落库后的后台增强：不拖住 submit 返回（面板即收、toast 即显）。
        // 提取完成经 enrichBody patch 回填；条目其间被删/正文被手改时静默让位。
        if schedulesBackgroundExtraction, let url = pendingExtractionURL, articleExtractor != nil {
            let id = saved.id
            Task { await enrichBody(id: id, url: url) }
        }
        return .created(saved, degradedMetadata: degraded)
    }

    /// 落库后的正文回填：提取 → patch（只补空缺语义——body 已非空即让位，
    /// 标题只在仍是域名壳占位时才轮到提取标题）。失败静默，不影响条目。
    /// 与 submit 登记处同款门控（B 站视频页跳过）：本方法可被单独调用，不赌调用方。
    func enrichBody(id: String, url: URL) async {
        guard let articleExtractor,
              ArticleExtractorLogic.shouldExtract(url),
              let current = library.item(id: id),
              current.body.isEmpty,
              let extraction = await articleExtractor.extract(url) else { return }
        // 标题只补空缺：现行标题还是 placeholder（域名壳）时才轮到提取标题
        let title = (current.title == url.host || current.title.isEmpty) ? extraction.title : nil
        try? library.patch(id: id, title: title, body: extraction.body)
    }

    // MARK: 内部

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
