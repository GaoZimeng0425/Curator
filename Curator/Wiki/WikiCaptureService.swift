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

    init(library: WikiLibrary, fetcher: any MetadataFetching, defaultSource: WikiSource = .manual) {
        self.library = library
        self.fetcher = fetcher
        self.defaultSource = defaultSource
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
                do {
                    let metadata = try await fetcher.fetch(url)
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
                    // 抓到的 favicon 落本地缓存（Caches/Curator/logos，不进资料库树）
                    if let faviconData = metadata.faviconData, let host = url.host {
                        _ = LogoStore.shared.store(host: host, data: faviconData)
                    }
                } catch let error as MetadataFetchError {
                    // 404/410 = 链接已死：报错拒收，不落「域名壳」条目
                    if case let .httpStatus(code) = error, code == 404 || code == 410 {
                        throw CaptureError.pageNotFound
                    }
                    degraded = true
                    if item.site == nil {
                        item.site = url.host
                    }
                } catch {
                    degraded = true
                    if item.site == nil {
                        item.site = url.host
                    }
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

        let saved = try library.create(item, preferredDirectory: "_inbox")
        return .created(saved, degradedMetadata: degraded)
    }

    // MARK: 内部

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
