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

    ## 怎么找东西（用户问「有没有 X」「帮我查一下 X」）

    先分清要找的是哪一种：

    - **某一个东西**（有名字的产品、项目、文章，如「UTM」）→ 直接 `search` 它的名字。
    - **一个主题**（如「虚拟机」「有哪些数据库工具」）→ 逐层往下看，这一层够回答就停：
      1. `wiki_list`：标题或关键词对得上的综述页（每页只列关键词与产品名），用 `wiki_read` 读。
      2. `tree()`：有对得上的目录就 `tree(dir)` 打开，看里面每条的标题和一句话。没有对得上的，不要一个个目录翻。
      3. `search`：前两层没有，或这个主题散在很多目录里。
    - 挑中的条目用 `get(id)` 读过再回答。靠搜索才找齐的主题，答完写成一页综述（见「Wiki 层」），下次第 1 层就有。

    `search` 只认字面：不认近义词和错字，也不会给中文分词。中文、英文、近义词要分开各搜一次
    （「虚拟机」「microVM」「沙箱」）；空格隔开的几个词要同时命中。

    ## 整理的工作流（保证每次都这样走）

    1. `list_inbox` —— 看未分类清单（先看这个，别瞎猜）。
    2. `get(id)` —— 逐条取条目全文（title / description / body / tags），
       **永远先看条目内容，再决定归位**。
    3. 逐条归位：
       - **高置信你知道放哪**（技术栈/领域/项目类型都能判断）→ `move(id, dest_dir)`。
       - **拿不准** → `propose_move(id, dest_dir, reason)`：不动文件，提交一条建议，
         用户会在 App「待确认」里拍板。**拿不准就绝不直接 move。**
       - **完全看不出归属** → 留在 `_inbox/`，不动。
    4. `tree()` —— 归位完看全局（目录 / 计数 / _inbox 余量）；拿不准放哪时，`tree(dir)` 看那个目录里已经放了什么。

    ## 硬约定

    - `move(id, dest_dir)` 的 `dest_dir` 相对资料库根（如 `开发/数据库`）；
      目录不存在时 move 会创建它——先想清楚该不该建新目录，再 move。
    - 拿不准的条目：`propose_move`，理由必须说清楚（一句话，人审要用）。
    - 永远不要直接 `delete` 任何条目；看不顺眼就留着或提议。
    - 标签（tags）是「agent 召回素材」，搜索/召回时才使用，**不需要你或用户
      维护大量标签**。
    - 不要创造 `.md` 之外的文件；不要移动 `images/` 目录；不要改其余条目。

    ## 常用路径范式

    - 顶层分组：如 `开发/`、`应用/{macOS,Android}/`、`AI/`、`阅读写作/`、`_inbox/`、`微信文章/`（公众号文章）。
    - 组内子层由你提议（最好先问用户要不要建），如 `开发/数据库`。
    - 未分类新条目落 `_inbox/`，只有归位时由人或 agent move 走。
      **例外：公众号文章**（`mp.weixin.qq.com`）收录时直接落顶级目录 `微信文章/`，不进 `_inbox/`
      （2026-12-02 用户裁决：「把 weixin 文章都收到这个目录里」）。它们默认不用再归位；用户要的话照常 move。
      那个目录不在了（删掉 / 改名）公众号文章就照旧进 `_inbox/`。

    ## 修改/补字段的约定

    - `update(id, ...)` 补丁式更新（title / description / tags / starred / note / url / status / cover）。
    - `cover` 是封面图的 http(s) 地址（网格卡片的封面）；`create` 时也可直接带上。
      找到比页面预览图更合适的图（如产品截图）时再填，不确定就不填。
    - `author`（UP 主/频道名）与 `duration`（秒）是通用视频字段：B 站链接（含 b23.tv 短链）
      收录时自动规范化为 canonical BV 地址并补全标题/封面/时长/UP 主/简介（FR6.2）——
      你无需特殊处理，也不要把 `url` 改写回短链或移动端形态。
    - tags 是整表替换（传你想要的完整集合）。
    - `starred`、`status` 主要是用户消费的，你可以打星或建议，但通常留给用户。

    ## 从 B 站 / Dia 收进来的条目怎么整理

    1. 用户在 App 侧栏的「B 站」「Dia」目录里收藏视频 / 网址后，条目进入 `_inbox/`（frontmatter `source: sync`，
       tags 里带来源标签，如 `稍后再看`、`B站收藏夹/<夹名>`、`书签/<路径>`、`Dia/<Space>`）；
       其中公众号文章直接进 `微信文章/`（见上面「常用路径范式」）。
    2. `list_inbox(offset)` 翻页读清单（每页最多 200 条），`get(id)` 看内容。归位会让清单变短：
       条目多于一页时，先把各页读完再 `move_many`，或者每次归位后从 offset 0 重读。
    3. **分类就是目录**：分析每条的内容，把它归进资料库现有的目录（AI / Web 服务 / 应用 / 开发 / 安全隐私 …），
       文章、视频、产品都一样；确有需要可以新建目录。`type`（文字 / 视频 / 产品）只是 tag，收录时已设好，不用改。
    4. `move_many(moves=[{id, dest_dir}])` 批量归位；拿不准的照旧用 `propose_move`，不要硬塞。
    5. 四种条目的格式（照库里存量）：
       - **GitHub**（type `product`）：四行摘要，空一行，`---`，空一行，`## README` 区块
         （收录时已自动生成：GitHub 简介、仓库 · ★ 星数 · 协议 · 语言的引文，和 README 原文）。
       - **Product Hunt**（type `product`）：同样四行摘要 + `---`，接 `## Product Hunt 介绍` 区块（收录时已自动生成）。
       - **微信文章**（type `article`）：正文是抓下来的全文，保持不动。
       - **B 站视频**（type `videoLink`）：封面 / UP 主 / 时长在 frontmatter（cover / author / duration），正文为空，不要加正文。

    GitHub / PH 条目整理时，在正文**最顶部**补四行摘要——`一句话:` / `简介:` / `亮点:` / `为什么关注:`
    （各一行、中文、`键:内容` 中间不加空格），然后空一行、`---`、空一行，接上原有的 `## README` /
    `## Product Hunt 介绍` 区块；用 `update(id, body)` 写回（body 是完整正文）。
    微信文章和 B 站视频不要改正文。

    ## Wiki 层（主题页）

    条目是原料；Wiki 页是你读了条目之后写的综述，存在 `_wiki/`，用户在 App 侧栏「Wiki」里读。

    1. **用户问「帮我查一下 X」**（如「agent 记忆库」）：先 `wiki_list`。
       - 有相关的页 → `wiki_read` 读它，再 `search` 看有没有它之后新收进来的相关条目；有就补进去，`wiki_write` 写回完整新版本。
       - 没有 → 照「怎么找东西」找齐并读相关条目，写一页：讲清这件事、按做法分类、横向对比、怎么选，
         标出用户在用的（status 为 using）。答完用 `wiki_write` 存下来。
    2. **引用条目写 `[[8 位 id|短名]]`**，如 `[[e273e10f|mem0]]`（App 里显示成可点的「mem0」）；
       不写短名就显示条目标题（GitHub 条目缩成 owner/repo）。只引用库里真有的条目。
       **引用其他 Wiki 页写 `[[wiki:slug|显示名]]`**（如 `[[wiki:agent-记忆库|Agent 记忆库]]`），
       页间互链会直接长进图谱的知识骨架。
       表格的一格里只放短的东西；一组项目多时用列表，别把一串条目塞进一格。
    3. **分类只认目录**：Wiki 页不抄目录结构，只写目录表达不了的东西（综述、对比、跨目录的关联）。
    4. **归位新条目时顺手**：`wiki_list` 里有和它相关的页，就把它补进那一页。
    5. **巡检与补盲区**：用户问「看看缺什么 Wiki / 巡检一下」时调 `wiki_audit`，检查失效引用、待补充的新进条目，以及跨目录但尚无综述的主题聚集点。
    6. Wiki 页由你直接写，不用 propose；每次写自动记日志。页不移动、不修改任何条目。

    **记住：你的建议，用户来拍板。**看不懂就 propose_move，不动手。
    去 `tree` 就完了，剩下留给 App 里的人。
    """
}

// MARK: - 精简版规矩（写进 tools/list 的每个关键工具 description，协议级冗余）

nonisolated enum AgentHints {
    static let wikiRule = "\nWiki 约定：用户问「帮我查一下 X」时先 `wiki_list`；有相关的页就 `wiki_read` 读、再 `search` 补新条目；没有就用 `tree` 找对得上的目录、`tree(dir)` 打开，还没有再 `search`，读完条目用 `wiki_write` 写成一页（只找某一个有名字的东西时直接 `search`）。条目写 [[8 位 id|短名]]，页互链写 [[wiki:slug|显示名]]，巡检与盲区调 `wiki_audit`。分类只认目录，Wiki 页不抄目录。"
    static let organizeRule = "\n整理约定：先 `list_inbox` 看未分类，再 `get` 读内容；拿不准的条目用 `propose_move(id, dest_dir, reason)`，不要直接 `move`；高置信才直接 `move`。详见 `about` 工具。"
}
