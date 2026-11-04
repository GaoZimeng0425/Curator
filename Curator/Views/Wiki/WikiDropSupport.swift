import Foundation
import UniformTypeIdentifiers

// MARK: - 拖拽载荷（URL / 图片字节；白名单两类）

/// 拖拽输入的载荷构造：链接不预设类型（视频域名识别归编排启发式），
/// 图片按 BR2.1 直定设计图。其余 UTI 静默忽略。
nonisolated enum WikiDropSupport {
    static func accepts(providers: [NSItemProvider]) -> Bool {
        providers.contains { provider in
            provider.hasItemConformingToTypeIdentifier(UTType.url.identifier)
                || provider.hasItemConformingToTypeIdentifier(UTType.image.identifier)
        }
    }

    /// URL 优先（更轻），图片次之；全失败返回 nil（报错面呈现原因）。
    static func loadPayload(from providers: [NSItemProvider]) async -> CapturePayload? {
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier),
               let payload = await loadURLPayload(provider)
            {
                return payload
            }
        }
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier),
               let payload = await loadImagePayload(provider)
            {
                return payload
            }
        }
        return nil
    }

    private static func loadURLPayload(_ provider: NSItemProvider) async -> CapturePayload? {
        guard let item = try? await provider.loadItem(
            forTypeIdentifier: UTType.url.identifier, options: nil
        ) else { return nil }
        // 同一 UTI 在不同来源下给 URL/NSData/NSString 三种形态，逐一归一
        let urlString: String? = switch item {
        case let url as URL: url.absoluteString
        case let data as Data: String(data: data, encoding: .utf8)
        case let string as String: string
        default: nil
        }
        guard let urlString else { return nil }
        return payload(urlString: urlString)
    }

    private static func loadImagePayload(_ provider: NSItemProvider) async -> CapturePayload? {
        // loadDataRepresentation 的 async 便捷重载在当前 SDK 下不可见，
        // continuation 包一层 completionHandler 形态（语义相同）。
        let data: Data? = await withCheckedContinuation { continuation in
            provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                continuation.resume(returning: data)
            }
        }
        guard let data, !data.isEmpty else { return nil }
        var payload = CapturePayload(source: .imageData, value: provider.suggestedName ?? "图片")
        payload.imageBytes = data
        payload.suggestedType = .designImage
        return payload
    }

    private static func payload(urlString: String) -> CapturePayload? {
        guard let url = URL(string: urlString),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https"
        else {
            return nil
        }
        return CapturePayload(source: .url, value: urlString)
    }
}
