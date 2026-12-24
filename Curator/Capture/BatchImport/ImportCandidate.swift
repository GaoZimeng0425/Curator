import Foundation

// MARK: - 批量收录的候选条目（261127-batch-import）

//
// 「批量收录」的数据面统一投影：Dia 的 tab / 书签、B 站的稍后再看 / 收藏夹，都摊平成
// 一张候选清单（标题 + 链接 + 来源标签）；收录动作复用现有 WikiCaptureService.submit，
// 判重 / 元数据抓取 / 落盘都是既有路径。
// 裁决口径（2026-11-27 用户）：只收元数据不抓正文；落 _inbox；来源记在 tags。

/// 来源标签的写法（用户 2026-11-27 选定的样例原样）：Dia 的 tab 按 Profile，
/// 书签按文件夹路径，B 站收藏夹按夹名，稍后再看单独成标签。
nonisolated enum ImportSourceTag {
    static func diaProfile(_ name: String) -> String {
        "Dia/\(name)"
    }

    /// 书签标签的第一段；书签栏直属的书签（不在任何文件夹里）就是这个不带斜杠的「书签」
    static let bookmarkTag = "书签"

    static func bookmark(path: [String]) -> String {
        ([bookmarkTag] + path).joined(separator: "/")
    }

    static func bilibiliFolder(_ name: String) -> String {
        "B站收藏夹/\(name)"
    }

    static let watchLater = "稍后再看"

    /// GitHub 上星标过的仓库（2026-12-02）：与「稍后再看」同一类——记的是用户在那边的动作，不是内容分类
    static let githubStars = "GitHub 星标"
}

/// 一条可收录的候选：来自某个清单，带来源标签。
nonisolated struct ImportCandidate: Identifiable, Equatable, Sendable {
    /// 清单内稳定键（tab id / 书签节点 id / bvid）——勾选状态按它记
    var id: String
    var title: String
    var url: String
    /// 落 frontmatter tags 的来源标签
    var sourceTag: String
    /// 来源已知的封面（B 站列表接口自带）；nil = 交给收录编排抓取
    var cover: String?
}

nonisolated enum ImportCandidateRules {
    /// 只有 http(s) 链接成条目：file:// 与浏览器内部页（dia:// 等）不成条目。
    static func isSupported(_ url: String) -> Bool {
        guard let scheme = URL(string: url)?.scheme?.lowercased() else { return false }
        return scheme == "http" || scheme == "https"
    }

    /// 与资料库判重同一把尺子：submit 派生条目 id 用的就是这把 key。
    static func libraryKey(for url: String) -> String {
        URLNormalizer.key(url)
    }

    /// 候选 → 收录载荷。清单自带的标题比抓取的新鲜，显式传入（编排层显式优先）；
    /// skipBodyExtraction = 元数据模式，正文留给「重新收集」。
    /// destDir = agent 判的目录（「目录/子目录」）：有就直达那个目录，没有落 `_inbox`。
    static func payload(for candidate: ImportCandidate, destDir: String? = nil) -> CapturePayload {
        CapturePayload(
            source: .url,
            value: candidate.url,
            tags: [candidate.sourceTag],
            title: candidate.title,
            cover: candidate.cover,
            destDir: destDir,
            skipBodyExtraction: true
        )
    }
}
