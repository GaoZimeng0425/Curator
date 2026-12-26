import Foundation

// MARK: - 详情页编辑用的草稿：只存用户改过的字段

//
// 2026-12-26 实查：此前离开详情页时把打开那一刻读进来的五个字段整份写回，没编辑过也写。打开一条没正文的
// 文章、等后台把正文补上、再点别的条目，刚补的正文和标题就被旧内容盖掉（资料库 12-25 10:50 那次同步里，
// 一篇微信文章的正文 19497 字变 0、标题退回域名，就是这样来的）。agent 经 MCP 改了正在看的那条，同样会被盖。

nonisolated struct ItemDraft: Equatable, Sendable {
    var title = ""
    var description = ""
    /// 逗号分隔，中英文逗号都认
    var tags = ""
    var note = ""
    var body = ""

    init() {}

    init(_ item: WikiItem) {
        title = item.title
        description = item.description ?? ""
        tags = item.tags.joined(separator: ", ")
        note = item.note
        body = item.body
    }

    var tagList: [String] {
        tags
            .split(whereSeparator: { $0 == "," || $0 == "，" })
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }
}

extension WikiLibrary {
    /// 把草稿存回库里：只写和 baseline（上次读入或存下时的样子）不同的字段，都没改就不写盘。
    func save(_ draft: ItemDraft, since baseline: ItemDraft, id: String) throws {
        guard draft != baseline else { return }
        _ = try patch(
            id: id,
            title: draft.title == baseline.title ? nil : draft.title,
            description: draft.description == baseline.description ? nil : .some(draft.description),
            tags: draft.tags == baseline.tags ? nil : draft.tagList,
            note: draft.note == baseline.note ? nil : draft.note,
            body: draft.body == baseline.body ? nil : draft.body
        )
    }
}
