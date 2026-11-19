import Foundation

// MARK: - Agent 使用手册（about 工具返回的单一来源）

/// 任何连上 Curator MCP 的 agent 都能拿到的整理手册。
/// 中文为主（本应用中文用户为主）；内容保持简短、可操作，不重复 tools/schema 里的细节。
nonisolated enum AgentManual {
    /// `about` 工具返回的完整手册
    static let aboutMarkdown: String = """
    # Curator MCP · 整理手册

    Curator 是一个「个人藏品 Wiki」资料库：每条藏品是一个 .md 文件。
    你（agent）被调用时，目标是把 `_inbox/` 里未分类的条目归位到合适的目录。

    ## 核心工作流（保证每次都这样走）

    1. `list_inbox` —— 看未分类清单（先看这个，别瞎猜）。
    2. `get(id)` —— 逐条取条目全文（title / description / body / tags），
       **永远先看条目内容，再决定归位**。
    3. 逐条归位：
       - **高置信你知道放哪**（技术栈/领域/项目类型都能判断）→ `move(id, dest_dir)`。
       - **拿不准** → `propose_move(id, dest_dir, reason)`：不动文件，提交一条建议，
         用户会在 App「待确认」里拍板。**拿不准就绝不直接 move。**
       - **完全看不出归属** → 留在 `_inbox/`，不动。
    4. `tree()` —— 归位完看全局（目录 / 计数 / _inbox 余量）。

    ## 硬约定

    - `move(id, dest_dir)` 的 `dest_dir` 相对资料库根（如 `开发/数据库`）；
      目录不存在时 move 会创建它——先想清楚该不该建新目录，再 move。
    - 拿不准的条目：`propose_move`，理由必须说清楚（一句话，人审要用）。
    - 永远不要直接 `delete` 任何条目；看不顺眼就留着或提议。
    - 标签（tags）是「agent 召回素材」，搜索/召回时才使用，**不需要你或用户
      维护大量标签**。
    - 不要创造 `.md` 之外的文件；不要移动 `images/` 目录；不要改其余条目。

    ## 常用路径范式

    - 顶层分组：如 `开发/`、`应用/{macOS,Android}/`、`AI/`、`阅读写作/`、`_inbox/`。
    - 组内子层由你提议（最好先问用户要不要建），如 `开发/数据库`。
    - 未分类新条目一律落 `_inbox/`，只有归位时由人或 agent move 走。

    ## 修改/补字段的约定

    - `update(id, ...)` 补丁式更新（title / description / tags / starred / note / url / status / cover）。
    - `cover` 是封面图的 http(s) 地址（网格卡片的封面）；`create` 时也可直接带上。
      找到比页面预览图更合适的图（如产品截图）时再填，不确定就不填。
    - `author`（UP 主/频道名）与 `duration`（秒）是通用视频字段：B 站链接（含 b23.tv 短链）
      收录时自动规范化为 canonical BV 地址并补全标题/封面/时长/UP 主/简介（FR6.2）——
      你无需特殊处理，也不要把 `url` 改写回短链或移动端形态。
    - tags 是整表替换（传你想要的完整集合）。
    - `starred`、`status` 主要是用户消费的，你可以打星或建议，但通常留给用户。

    **记住：你的建议，用户来拍板。**看不懂就 propose_move，不动手。
    去 `tree` 就完了，剩下留给 App 里的人。
    """
}

// MARK: - 精简版规矩（写进 tools/list 的每个关键工具 description，协议级冗余）

nonisolated enum AgentHints {
    static let organizeRule = "\n整理约定：先 `list_inbox` 看未分类，再 `get` 读内容；拿不准的条目用 `propose_move(id, dest_dir, reason)`，不要直接 `move`；高置信才直接 `move`。详见 `about` 工具。"
}
