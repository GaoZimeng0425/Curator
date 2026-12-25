import Foundation

// MARK: - MCP 工具定义

@MainActor
enum WikiMCPToolDefinitions {
    static let definitions: [[String: Any]] = [
        searchDefinition, treeDefinition, listInboxDefinition, getDefinition,
        createDefinition, updateDefinition, moveDefinition, deleteDefinition,
        proposeMoveDefinition, aboutDefinition, moveManyDefinition,
        wikiListDefinition, wikiReadDefinition, wikiWriteDefinition, wikiDeleteDefinition,
        wikiAuditDefinition,
    ]

    private static let searchDefinition: [String: Any] = [
        "name": "search",
        "title": "搜索资料库",
        "description": "按字面找条目：标题 / 标签 / 链接 / 描述 / 正文里包含这个词就算命中，标题命中排最前。不认近义词和错字，"
            + "中文、英文、近义词分开各搜一次；空格隔开的几个词要同时命中。找某一个有名字的东西直接用它；查一个主题先看 wiki_list 和 tree。",
        "inputSchema": objectSchema(
            properties: [
                "query": ["type": "string", "description": "搜索关键词，如 「终端」「swift」「#ui」中的 ui"],
                "limit": ["type": "integer", "description": "最多返回条数，默认 20，上限 100", "minimum": 1, "maximum": 100],
            ],
            required: ["query"]
        ),
    ]

    private static let treeDefinition: [String: Any] = [
        "name": "tree",
        "title": "目录树",
        "description": "按目录逐层找条目。不带 dir：全库的目录与条数（含 _inbox 待整理计数）。带 dir：打开那个目录，"
            + "列出子目录，以及直接放在里面的条目（id、标题、一句话），每页最多 200 条。查一个主题时，先看 wiki_list 有没有综述，没有再用它；找某一个有名字的东西直接用 search。",
        "inputSchema": objectSchema(
            properties: [
                "dir": ["type": "string", "description": "要打开的目录，写从资料库根开始的完整路径，如 「开发/数据库」；缺省 = 全库"],
                "offset": ["type": "integer", "description": "条目的起始位置，默认 0；只在带 dir 时有用", "minimum": 0],
            ],
            required: []
        ),
    ]

    private static let listInboxDefinition: [String: Any] = [
        "name": "list_inbox",
        "title": "待整理列表",
        "description": "列出全部未归位（_inbox/）的条目：id、标题、链接。归位前先看这份清单。支持 offset 翻页（每页最多 200 条）；批量归位用 move_many。" + AgentHints.organizeRule,
        "inputSchema": objectSchema(
            properties: [
                "offset": ["type": "integer", "description": "起始位置，默认 0；每页最多 200 条", "minimum": 0],
            ],
            required: []
        ),
    ]

    private static let getDefinition: [String: Any] = [
        "name": "get",
        "title": "读取条目",
        "description": "返回条目的完整原始 markdown（frontmatter + 正文）。id 为 8 位小写 hex（见 list_inbox / search）。",
        "inputSchema": objectSchema(
            properties: [
                "id": ["type": "string", "description": "条目 id，如 a1b2c3d4"],
            ],
            required: ["id"]
        ),
    ]

    private static let createDefinition: [String: Any] = [
        "name": "create",
        "title": "收录一条",
        "description": "一键收录到 _inbox（url 判重，重复收录不建新条目）；url 缺省时 title 必填（手录技术栈等）。落库后条目归 agent 归位（move）。",
        "inputSchema": objectSchema(
            properties: [
                "url": ["type": "string", "description": "http(s) 链接；带则按链接收录"],
                "title": ["type": "string", "description": "标题；url 缺省时必填"],
                "tags": stringArraySchema("标签列表"),
                "description": ["type": "string", "description": "一句话摘要（og:description 会预填，可覆盖）"],
                "body": ["type": "string", "description": "正文 markdown（原样保存）"],
                "cover": ["type": "string", "description": "封面图地址（http(s) 图片链接，如页面的 og:image）；网格卡片用它做封面，不传则自动抓页面预览图"],
            ],
            required: []
        ),
    ]

    private static let updateDefinition: [String: Any] = [
        "name": "update",
        "title": "更新条目",
        "description": "补丁式更新：只更新提供的字段；tags 整表替换；url 修改不重算 id；status 传空串可清除；body 是正文整体替换（原样保存）。不提供的字段保持原值。",
        "inputSchema": objectSchema(
            properties: [
                "id": ["type": "string", "description": "条目 id"],
                "title": ["type": "string"],
                "description": ["type": "string", "description": "传空串可清除描述"],
                "tags": stringArraySchema("完整标签表（替换，不是追加）"),
                "starred": ["type": "boolean", "description": "星标/取消星标"],
                "status": ["type": "string", "description": "状态四段 wants/tried/using/abandoned；传空串清除", "enum": ["wants", "tried", "using", "abandoned", ""]],
                "note": ["type": "string", "description": "用户笔记（多行；传空串清除）"],
                "url": ["type": "string", "description": "修正链接；id 不变"],
                "cover": ["type": "string", "description": "封面图地址（http(s) 图片链接）；传空串清除"],
                "body": ["type": "string", "description": "正文 markdown 整体替换（原样保存）；传空串清空正文"],
            ],
            required: ["id"]
        ),
    ]

    private static let moveDefinition: [String: Any] = [
        "name": "move",
        "title": "归位条目",
        "description": "把条目移动到 dest_dir（相对资料库根；目录不存在会创建——这是唯一允许建目录的口子）。id 不变。",
        "inputSchema": objectSchema(
            properties: [
                "id": ["type": "string"],
                "dest_dir": ["type": "string", "description": "目标目录，如 「开发/工具」「设计/灵感」，顶层不允许 .."],
            ],
            required: ["id", "dest_dir"]
        ),
    ]

    private static let proposeMoveDefinition: [String: Any] = [
        "name": "propose_move",
        "title": "建议归位（不动文件）",
        "description": "整理未分类时不要直接 move 拿不准的条目——用它提交建议：id + dest_dir（相对资料库根，可建目录）+ 一句话理由。高置信条目可以直接 move；拿不准的提案等人拍板（app 侧栏「待确认」逐条采纳/否决）。采纳 = 实施真 move。" + AgentHints.organizeRule,
        "inputSchema": objectSchema(
            properties: [
                "id": ["type": "string", "description": "条目 id，如 a1b2c3d4"],
                "dest_dir": ["type": "string", "description": "建议目录（相对根，如 「开发/数据库」；可含中文）"],
                "reason": ["type": "string", "description": "一句话理由（人审用）"],
            ],
            required: ["id", "dest_dir", "reason"]
        ),
    ]

    private static let aboutDefinition: [String: Any] = [
        "name": "about",
        "title": "整理手册（先读这个）",
        "description": "Curator 的基本使用约定与完整整理流程（任何 agent 接入后应先读）：list_inbox → get(id) → move(高置信)/propose_move(拿不准)。返回 Markdown。\n" + AgentHints.organizeRule,
        "inputSchema": objectSchema(properties: [:], required: []),
    ]

    private static let moveManyDefinition: [String: Any] = [
        "name": "move_many",
        "title": "批量归位",
        "description": "批量归位：moves 为 [{id, dest_dir}]，逐条生效，失败的在回复里逐条列出。分类就是目录——分析内容后把条目归进资料库现有的目录（需要时可以新建）。",
        "inputSchema": objectSchema(
            properties: [
                "moves": [
                    "type": "array",
                    "items": [
                        "type": "object",
                        "properties": [
                            "id": ["type": "string", "description": "条目 id，8 位小写 hex（见 list_inbox）"],
                            "dest_dir": ["type": "string", "description": "目标目录，相对资料库根，如 「开发/工具」"],
                        ],
                        "required": ["id", "dest_dir"],
                    ],
                    "description": "要归位的条目，一次可以很多条",
                ],
            ],
            required: ["moves"]
        ),
    ]

    private static let deleteDefinition: [String: Any] = [
        "name": "delete",
        "title": "删除条目",
        "description": "移入系统废纸篓（可恢复）。谨慎使用——优先用 move 归位而不是删除。",
        "inputSchema": objectSchema(
            properties: [
                "id": ["type": "string"],
            ],
            required: ["id"]
        ),
    ]

    // MARK: schema 原语

    static func objectSchema(properties: [String: Any], required: [String]) -> [String: Any] {
        var schema: [String: Any] = [
            "type": "object",
            "properties": properties,
        ]
        if required.isEmpty {
            schema["additionalProperties"] = false
        } else {
            schema["required"] = required
        }
        return schema
    }

    static func stringArraySchema(_ description: String) -> [String: Any] {
        ["type": "array", "items": ["type": "string"], "description": description]
    }
}
