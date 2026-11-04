import Foundation

// MARK: - 契约 C1：library core 端口（u1 拥有，u2/u4/u5/u6 消费）

/// 条目写读面：判重查询 / 收录落库 / 显式更新 / 快照投影。
protocol ItemStoring {
    func find(_ canonicalKey: String) -> LibraryItem?
    func upsert(_ draft: ItemDraft) throws -> UpsertResult
    @discardableResult
    func update(canonicalKey: String, applying change: ItemChange) throws -> Bool
    func snapshot() -> LibrarySnapshot
}

/// 状态覆盖面：状态/收藏/笔记/已阅按 canonicalKey 弱挂载（BR2.1/BR2.2）。
/// 为什么不抛错：状态写入是用户即时动作，失败只留痕不阻断交互（契约 C1 语义）。
protocol UserMarking {
    func mark(_ canonicalKey: String, _ change: UserMarkChange)
}

/// 契约 C1 的消费面聚合：消费单元只 import 这个端口，不触碰 ItemStore 具体类型——
/// v1 内禁止 breaking；新增能力一律以协议扩展给默认实现。
typealias LibraryCorePort = ItemStoring & UserMarking

extension ItemStore: ItemStoring, UserMarking {}

// MARK: - 契约 C2 接缝（已由 u2-capture-core 落地）

// C2 收录端口形状（CaptureSource/CapturePayload/CaptureOutcome/CaptureSubmitting/CaptureError）
// 已迁至 Curator/Capture/CapturePayload.swift——契约所有权归提供单元（u2），
// 本文件从此只承载 C1，C2 演进不再触碰 u1 侧代码。
