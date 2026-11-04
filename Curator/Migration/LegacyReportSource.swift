import Foundation

// MARK: - 加载产物

/// md 全量解析产物：drafts 供迁移写入，skipped 是损坏文件差异行（NFR5 降级证据）。
struct LegacyReportLoad {
    let drafts: [ItemDraft]
    let skipped: [Discrepancy]
}

// MARK: - md 报告退役封装（tech-stack T1 / BR6.6）

/// 旧报告 md 的只读退役封装：**只调用既有 DailyReportParser，不修改**
/// （解析语义与 v0.1 完全一致 = 归并结果不变的实现基础，AC4.1.4）。
/// 文件句柄只读打开，迁移任何阶段不写不删报告文件（NEVER 规则）。
@MainActor
final class LegacyReportSource {
    let rootURL: URL
    private let draftSource: any ItemDraftSourcing

    init(rootURL: URL, draftSource: any ItemDraftSourcing = ItemDraftSource()) {
        self.rootURL = rootURL
        self.draftSource = draftSource
    }

    /// 检测用的日报文件计数（沿用 v0.1 LibraryStore 的日报文件名约定）。
    static func dailyFileCount(rootURL: URL) -> Int {
        var count = 0
        for source in Source.allCases {
            let dir = rootURL.appending(path: source.handbookDirectoryName)
            guard let files = try? FileManager.default.contentsOfDirectory(
                at: dir, includingPropertiesForKeys: nil
            ) else { continue }
            count += files.filter { isDailyReport($0) }.count
        }
        return count
    }

    /// 日报文件名形状 `YYYY-MM-DD.md`——与 LibraryStore.isDailyReport 同约定
    /// （退役封装只镜像约定，不复制解析语义）。
    private static func isDailyReport(_ url: URL) -> Bool {
        url.lastPathComponent.range(
            of: #"^\d{4}-\d{2}-\d{2}\.md$"#, options: .regularExpression
        ) != nil
    }

    /// 全量解析：三源目录下全部日报 → DailyReportParser → ItemDraft 序列
    /// （经 ItemDraftSourcing 注入位构造——BR6.1a 唯一授权入口）。
    /// 损坏文件（读不出 UTF-8）跳过入 skipped 清单（NFR5）——不阻断其余文件。
    func loadAll() throws -> LegacyReportLoad {
        var drafts: [ItemDraft] = []
        var skipped: [Discrepancy] = []
        for source in Source.allCases {
            let dir = rootURL.appending(path: source.handbookDirectoryName)
            // 某一源目录缺失是正常形态（v0.1 亦如此）——跳过该源继续其余
            let files = (try? FileManager.default.contentsOfDirectory(
                at: dir, includingPropertiesForKeys: nil
            )) ?? []
            let dailyFiles = files
                .filter { Self.isDailyReport($0) }
                .sorted { $0.lastPathComponent < $1.lastPathComponent }
            for file in dailyFiles {
                guard let text = try? String(contentsOf: file, encoding: .utf8) else {
                    // md 只读不可修复（BR6.6）——用户修文件是唯一出路，
                    // 迁移只能跳过并把文件名呈报进差异清单（可定位可重试）。
                    skipped.append(Discrepancy(
                        canonicalKey: nil,
                        kind: .countMismatch,
                        detail: "损坏日报已跳过:\(source.handbookDirectoryName)/\(file.lastPathComponent)"
                    ))
                    continue
                }
                let entries = DailyReportParser.parse(
                    markdown: text, fileName: file.lastPathComponent, source: source
                )
                drafts += entries.map { draft(for: $0) }
            }
        }
        return LegacyReportLoad(drafts: drafts, skipped: skipped)
    }

    // MARK: ProjectEntry → ItemDraft（md 侧字段的最小忠实映射）

    /// draft 构造必经注入位（draft(url:)）；内容字段随后覆写——
    /// 类型固定 .product：三本日报的条目全部是「产品/仓库链接」形态。
    private func draft(for entry: ProjectEntry) -> ItemDraft {
        var draft = draftSource.draft(url: entry.primaryURL)
        draft.title = entry.name
        draft.purpose = entry.tagline ?? entry.oneLiner
        // 文件名日期是唯一可靠收录日；缺失时取纪元零点保证确定性（不做隐式 .now，
        // 否则同一样本两次迁移 capturedAt 漂移、幂等重跑失去可比性）。
        draft.capturedAt = entry.collectedDate ?? Date(timeIntervalSince1970: 0)
        draft.tags = entry.tags
        draft.sourceSite = URL(string: entry.primaryURL)?.host()
        draft.body = Self.composedBody(entry)
        return draft
    }

    /// 报告的富文本字段合并进 body：迁移不丢日报作者的陈述（简介/亮点/动态/理由/注意）。
    private static func composedBody(_ entry: ProjectEntry) -> String? {
        var parts: [String] = []
        if let oneLiner = entry.oneLiner {
            parts.append("一句话:\(oneLiner)")
        }
        if let summary = entry.summary {
            parts.append("简介:\(summary)")
        }
        if let highlights = entry.highlights {
            parts.append("亮点:\(highlights)")
        }
        if let recent = entry.recentActivity {
            parts.append("最近动态:\(recent)")
        }
        if let why = entry.whyFollow {
            parts.append("为什么关注:\(why)")
        }
        if let note = entry.collectorNote {
            parts.append("注意:\(note)")
        }
        return parts.isEmpty ? nil : parts.joined(separator: "\n")
    }
}
