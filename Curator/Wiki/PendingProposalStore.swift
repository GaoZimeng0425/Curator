import Foundation

// MARK: - 建议归位存储（agent propose_move → 待确认清单）

//
// JSONL 行式落盘（每行一个建议），写 = 原子替换（tmp+rename），读 = 宽容解析（坏行跳过）。
// 位置：Application Support/Curator/pending-moves.jsonl —— 不污染资料库根。
// 两个进程都会访问（GUI 轮询刷新 + `Curator --mcp` 提交），append 与全量重写都不锁，
// 小文件、人低频操作，原子重写足够保证不半截损坏。

nonisolated struct Proposal: Codable, Equatable, Sendable {
    /// 条目 id（8 位小写 hex）
    var id: String
    /// 建议归位目录（相对资料库根；"" = 根）
    var destDir: String
    /// 一句话理由（agent 给的，人审用）
    var reason: String
    /// 提交时间
    var proposedAt: Date
}

final nonisolated class PendingProposalStore: @unchecked Sendable {
    static let shared = PendingProposalStore()

    private let fileURL: URL

    /// 测试用注入路径；App 走 shared（默认位置）
    init(fileURL: URL) {
        self.fileURL = fileURL
    }

    private convenience init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first ?? FileManager.default.homeDirectoryForCurrentUser
        let dir = base.appending(path: "Curator", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        self.init(fileURL: dir.appending(path: "pending-moves.jsonl"))
    }

    // MARK: 读（宽容）

    func load() -> [Proposal] {
        guard let text = try? String(contentsOf: fileURL, encoding: .utf8) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return text.split(separator: "\n").compactMap { line in
            try? decoder.decode(Proposal.self, from: Data(line.utf8))
        }
    }

    // MARK: 写

    func add(id: String, destDir: String, reason: String, now: Date = .now) throws {
        var existing = load()
        existing.append(Proposal(id: id, destDir: destDir, reason: reason, proposedAt: now))
        try rewrite(existing)
    }

    /// 移除匹配 id 的全部建议（采纳/否决后；observe: 同 id 多条 = 以最新为准）
    func remove(id: String) throws {
        try rewrite(load().filter { $0.id != id })
    }

    func removeAll() throws {
        try? FileManager.default.removeItem(at: fileURL)
    }

    private func rewrite(_ proposals: [Proposal]) throws {
        let dir = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let lines = try proposals.map { proposal in
            try String(decoding: encoder.encode(proposal), as: UTF8.self)
        }
        let tmp = dir.appending(path: ".pending-moves.\(UUID().uuidString).tmp")
        try Data(lines.joined(separator: "\n").utf8).write(to: tmp)
        if FileManager.default.fileExists(atPath: fileURL.path) {
            _ = try FileManager.default.replaceItemAt(fileURL, withItemAt: tmp)
        } else {
            try FileManager.default.moveItem(at: tmp, to: fileURL)
        }
    }
}
