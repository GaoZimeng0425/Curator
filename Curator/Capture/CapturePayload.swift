import Foundation

// MARK: - 契约 C2：收录端口形状（u2 拥有，u3/u4 消费）

// 为什么整组形状从 U1 的 LibraryCorePort.swift 迁来：契约所有权归提供单元——
// u1 的端口文件从此只承载 C1，C2 的演进不再触碰 u1 侧代码。

/// 收录来源三态：链接 / 图片字节 / 纯名称（技术栈手录）。
enum CaptureSource: String, Codable, Hashable {
    case url
    case imageData
    case name
}

/// 收录载荷：来自弹窗/拖拽/扩展/分享的不可信输入，字段形状冻结于契约 C2 v1。
/// source=url 时 value 为 URL 文本；source=name 时 value 为名称；
/// source=imageData 时 imageBytes 必填（BR2.7）。
struct CapturePayload {
    var source: CaptureSource
    var value: String
    var imageBytes: Data?
    /// 调用方已知类型时直传（扩展识别结果），nil 交给编排推断（BR2.1）
    var suggestedType: ItemType?
    var note: String?
    var tags: [String] = []
    var comboItems: [String]?
    var purpose: String?
    /// C2 增补（u7，Q2=A，additive）：扩展提取的正文进文章条目（AC5.2.1）。
    /// 旧调用方不传即 nil，既有路径零变化。
    var body: String?
    /// C2 增补：扩展侧标题——比服务端补抓元数据新鲜，编排层优先采用（W3.3）。
    var title: String?
    /// C2 增补：favicon 的 wire 形态=base64 字符串（u3 暂存字段为 String，W3.2），
    /// 编排层解码后走既有 ImageStoring 落盘。
    var favicon: String?
    /// 封面图地址（http(s)；MCP create 直传），落 frontmatter `cover`
    var cover: String?
    /// C2 增补（261122-android-share-capture，FR1.6 · 2026-11-23 编排裁定）：
    /// 可选目的地目录——手机分享面板的目录选择直达落盘点。目录语义与 move 一致
    /// （相对根/不存在则创建=唯一建目录口子/拒绝绝对路径与 `..`）。
    /// 回环通道（ShareExtension/MCP）从不携带：nil = 缺省落点——公众号文章进「微信文章」、其余落 `_inbox/`
    /// （2026-12-02 起，规则在 CaptureRouting）。显式给了就以它为准，公众号文章也一样
    var destDir: String?
    /// C2 增补（261127-batch-import，2026-11-27 用户裁决「先只收元数据」）：
    /// true = 落库后不派后台正文提取（批量收录口径；正文之后经「重新收集」按需补）。
    /// 旧调用方不传即 false，既有路径零变化。
    var skipBodyExtraction: Bool = false
}

/// C2 错误面：调用方保留输入自行呈现（FR7.3 同型），库里不落半成品。
enum CaptureError: Error, Equatable {
    /// 图片不可读/损坏（AC1.4.3：报错说明原因且不产生半成品）
    case invalidImage
    /// 编排内部错误（契约 C2：编排内部错误抛 CaptureError）
    case internalFailure(String)
    /// 链接已死（404/410）：报错拒收，不产生「域名壳」条目
    case pageNotFound
}

extension CaptureError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .invalidImage: "图片不可读或已损坏"
        case let .internalFailure(detail): "内部错误：\(detail)"
        case .pageNotFound: "页面不存在（404/410），链接已死——未收录"
        }
    }
}
