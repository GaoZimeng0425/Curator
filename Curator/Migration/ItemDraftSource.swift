import Foundation

// MARK: - key 推导唯一授权入口（BR6.1a / fd R-09 / tech-stack T4）

/// C1 增补请求（owner=u1）的注入协议位：draft(url:)/draft(name:) 两方法形，
/// 字段集 = ItemDraft 既有形状。落地前 U6 只依赖此协议；C1 增补落地后
/// 换接 U1 的正式实现，迁移器零改动——同 U4 挂起接缝模式。
/// 迁移器内出现第二套 key 推导 = 违反 AC4.1.4/ALWAYS 规则。
protocol ItemDraftSourcing {
    /// URL 型条目（md 报告全部走此入口）：返回的 draft 已携带 url，
    /// canonicalKey 推导（URLNormalizer 语义）收在 U1。
    func draft(url: String) -> ItemDraft
    /// 名称型条目（无 URL 的手录形态，迁移路径当前不产生，预留契约对称）。
    func draft(name: String) -> ItemDraft
}

/// 临时实现：构造 ItemDraft 本身即触发 U1 的 key 推导——
/// ItemDraft.canonicalKey 调 URLNormalizer（同一实现、零复制）。
struct ItemDraftSource: ItemDraftSourcing {
    func draft(url: String) -> ItemDraft {
        // title 先以 URL 占位：key 推导只看 url，占位不参与归并；
        // 调用方随后覆写 title 等内容字段（draft 是值类型，改不动 key 语义锚点）。
        ItemDraft(type: .product, title: url, url: url, origin: .report)
    }

    func draft(name: String) -> ItemDraft {
        ItemDraft(type: .techStack, title: name, origin: .report)
    }
}
