@testable import Curator
import XCTest

// MARK: - MCP server 契约（双代际握手 + 8 个工具的 markdown 闭环）

//
// 临时目录 + 桩抓取器：create→get→search→move→update 全路径覆盖；
// delete 不执行（trashItem 会进真实废纸篓，副作用外排）——只测无效 id / 未找到分支。

@MainActor
final class WikiMCPServerTests: XCTestCase {
    private var root: URL!
    private var server: WikiMCPServer!

    override func setUpWithError() throws {
        let dir = FileManager.default.temporaryDirectory
            .appending(path: "curator-mcp-tests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        root = dir
        server = WikiMCPServer(root: dir, fetcher: StubMCPFetcher())
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    // MARK: 传输辅助

    private func rpc(_ method: String, params: [String: Any]? = nil, id: Any = 1) async -> [String: Any] {
        var payload: [String: Any] = ["jsonrpc": "2.0", "id": id, "method": method]
        if let params {
            payload["params"] = params
        }
        let line = String(decoding: try! JSONSerialization.data(withJSONObject: payload), as: UTF8.self)
        let out = await server.handleLine(line)
        return (try? JSONSerialization.jsonObject(with: Data(out!.utf8)) as? [String: Any]) ?? [:]
    }

    private func tool(_ name: String, _ arguments: [String: Any], id: Any = 7) async -> [String: Any] {
        await rpc("tools/call", params: ["name": name, "arguments": arguments], id: id)
    }

    private func resultDict(_ response: [String: Any]) -> [String: Any] {
        response["result"] as? [String: Any] ?? [:]
    }

    private func toolText(_ response: [String: Any]) -> String {
        let content = resultDict(response)["content"] as? [[String: Any]]
        return content?.first?["text"] as? String ?? ""
    }

    private func toolIsError(_ response: [String: Any]) -> Bool {
        resultDict(response)["isError"] as? Bool ?? false
    }

    private func modernMeta(_ version: String = "2026-07-28", capabilities: [String: Any]? = [:]) -> [String: Any] {
        var meta: [String: Any] = ["io.modelcontextprotocol/protocolVersion": version]
        if let capabilities {
            meta["io.modelcontextprotocol/clientCapabilities"] = capabilities
        }
        return ["_meta": meta]
    }

    // MARK: 代际握手

    func testInitializeNegotiatesLegacyVersion() async {
        let response = await rpc("initialize", params: [
            "protocolVersion": "2025-11-25",
            "capabilities": [:],
            "clientInfo": ["name": "test-client", "version": "0.0.1"],
        ], id: 42)
        XCTAssertEqual(response["id"] as? Int, 42)
        let result = resultDict(response)
        XCTAssertEqual(result["protocolVersion"] as? String, "2025-11-25")
        XCTAssertEqual((result["capabilities"] as? [String: Any])?.keys.contains("tools"), true)
        XCTAssertEqual((result["serverInfo"] as? [String: Any])?["name"] as? String, "curator")
    }

    func testDiscoverReturnsSupportedVersions() async {
        let response = await rpc("server/discover", params: modernMeta(), id: "discover-1")
        XCTAssertEqual(response["id"] as? String, "discover-1")
        let result = resultDict(response)
        XCTAssertEqual(result["resultType"] as? String, "complete")
        let supported = result["supportedVersions"] as? [String]
        XCTAssertEqual(supported, ["2026-07-28", "2025-11-25"])
        let serverInfo = (result["_meta"] as? [String: Any])?["io.modelcontextprotocol/serverInfo"] as? [String: Any]
        XCTAssertEqual(serverInfo?["name"] as? String, "curator")
    }

    func testModernRejectsUnknownProtocolVersion() async {
        let response = await rpc("server/discover", params: modernMeta("1900-01-01"), id: 9)
        let error = response["error"] as? [String: Any]
        XCTAssertEqual(error?["code"] as? Int, -32022)
        let data = error?["data"] as? [String: Any]
        XCTAssertEqual(data?["supported"] as? [String], ["2026-07-28", "2025-11-25"])
        XCTAssertEqual(data?["requested"] as? String, "1900-01-01")
    }

    func testModernRequiresClientCapabilities() async {
        let response = await rpc("tools/list", params: ["_meta": [
            "io.modelcontextprotocol/protocolVersion": "2026-07-28",
        ]], id: 10)
        let error = response["error"] as? [String: Any]
        XCTAssertEqual(error?["code"] as? Int, -32602)
    }

    func testToolsListIsDeterministicSixteenTools() async {
        let legacy = await rpc("tools/list", id: 11)
        let names = (resultDict(legacy)["tools"] as? [[String: Any]])?.compactMap { $0["name"] as? String }
        XCTAssertEqual(names, [
            "search", "tree", "list_inbox", "get", "create", "update", "move", "delete", "propose_move", "about", "move_many",
            "wiki_list", "wiki_read", "wiki_write", "wiki_delete", "wiki_audit",
        ])
        let modern = await rpc("tools/list", params: modernMeta(), id: 12)
        XCTAssertEqual(resultDict(modern)["resultType"] as? String, "complete")
    }

    func testUnknownToolReturnsInvalidParams() async {
        let response = await tool("nope", [:])
        let error = response["error"] as? [String: Any]
        XCTAssertEqual(error?["code"] as? Int, -32602)
    }

    func testPing() async {
        let response = await rpc("ping", id: 13)
        XCTAssertEqual(response["id"] as? Int, 13)
        XCTAssertNotNil(response["result"])
    }

    /// 回归（2026-11-04 线上实况）：旧代际客户端在 _meta 只放 sessionID（无 version），
    /// 必须按旧代际服务，不得报 -32602「缺 protocolVersion」。
    func testLegacyClientWithSessionIdOnlyMetaIsServed() async {
        let sessionOnly: [String: Any] = ["_meta": ["ai.opencode/sessionID": "ses_test"]]
        let list = await rpc("tools/list", params: sessionOnly, id: 33)
        XCTAssertNil(list["error"])
        XCTAssertEqual((resultDict(list)["tools"] as? [[String: Any]])?.count, 16, "11 个整理工具 + 5 个 Wiki 工具（2026-12-02 增 wiki_audit）")

        let call = await rpc("tools/call", params: [
            "name": "tree",
            "arguments": [:],
            "_meta": ["ai.opencode/sessionID": "ses_test"],
        ], id: 34)
        XCTAssertNil(call["error"])
        let result = resultDict(call)
        XCTAssertNotNil(result["content"])
        XCTAssertNil(result["resultType"], "旧代际不下发 resultType")
    }

    /// 回归（2026-11-06 线上实况）：ZCode 走现代代际，tools/list 结果缺 ttlMs / cacheScope
    /// 即整表拒收（Invalid result for tools/list）——现代代际必带缓存提示，旧代际不下发。
    func testModernToolsListCarriesCacheHints() async {
        let modern = await rpc("tools/list", params: modernMeta(), id: 14)
        let modernResult = resultDict(modern)
        XCTAssertEqual(modernResult["cacheScope"] as? String, "public")
        XCTAssertEqual(modernResult["ttlMs"] as? Int, 3_600_000)
        XCTAssertEqual((modernResult["tools"] as? [[String: Any]])?.count, 16, "11 个整理工具 + 5 个 Wiki 工具（2026-12-02 增 wiki_audit）")

        let legacy = await rpc("tools/list", id: 15)
        let legacyResult = resultDict(legacy)
        XCTAssertNil(legacyResult["ttlMs"], "旧代际不下发缓存提示")
        XCTAssertNil(legacyResult["cacheScope"], "旧代际不下发缓存提示")
    }

    // MARK: 工具闭环

    func testCreateGetSearchMoveUpdateFlow() async throws {
        let created = await tool("create", [
            "url": "https://example.com/ghostty",
            "title": "Ghostty",
            "tags": ["terminal"],
        ])
        XCTAssertFalse(toolIsError(created))
        let createText = toolText(created)
        XCTAssertTrue(createText.contains("_inbox/"), createText)
        let id = try XCTUnwrap(firstHexId(in: createText))

        // 判重：同 URL 再收录不新建
        let again = await tool("create", ["url": "https://example.com/ghostty"])
        XCTAssertTrue(toolText(again).contains("已在库"))

        // get：返回原始 markdown
        let got = await tool("get", ["id": id])
        XCTAssertTrue(toolText(got).contains("title: Ghostty"))
        XCTAssertTrue(toolText(got).contains("tags: [terminal]"))

        // search：能搜到
        let found = await tool("search", ["query": "Ghostty"])
        XCTAssertTrue(toolText(found).contains(id))

        // move：归位并自动建目录
        let moved = await tool("move", ["id": id, "dest_dir": "开发/工具"])
        XCTAssertFalse(toolIsError(moved))
        XCTAssertTrue(toolText(moved).contains("开发/工具/"))

        // tree：新目录出现且计数正确
        let tree = await tool("tree", [:])
        XCTAssertTrue(toolText(tree).contains("开发/"))
        XCTAssertTrue(toolText(tree).contains("工具/"))

        // update：tags 整表替换 + starred
        let updated = await tool("update", ["id": id, "tags": ["swift", "gpu"], "starred": true])
        XCTAssertFalse(toolIsError(updated))
        let afterUpdate = await tool("get", ["id": id])
        XCTAssertTrue(toolText(afterUpdate).contains("tags: [swift, gpu]"))
        XCTAssertTrue(toolText(afterUpdate).contains("starred: true"))

        // move 拒绝穿越
        let escape = await tool("move", ["id": id, "dest_dir": "../escape"])
        XCTAssertTrue(toolIsError(escape))
        XCTAssertTrue(toolText(escape).contains("invalid_params"))
    }

    // MARK: 封面（cover）

    func testCreateWithCoverWritesField() async throws {
        let created = await tool("create", [
            "url": "https://example.com/cover-case",
            "cover": "https://cdn.example.com/og.jpg",
        ])
        XCTAssertFalse(toolIsError(created), toolText(created))
        let id = try XCTUnwrap(firstHexId(in: toolText(created)))
        let got = await tool("get", ["id": id])
        XCTAssertTrue(toolText(got).contains("cover: https://cdn.example.com/og.jpg"), toolText(got))
    }

    func testCreateRejectsNonHTTPCover() async {
        let response = await tool("create", ["title": "坏封面", "cover": "file:///etc/passwd"])
        XCTAssertTrue(toolIsError(response))
        XCTAssertTrue(toolText(response).contains("invalid_params"), toolText(response))
    }

    func testUpdateSetsAndClearsCover() async throws {
        let created = await tool("create", ["title": "封面更新"])
        let id = try XCTUnwrap(firstHexId(in: toolText(created)))

        let set = await tool("update", ["id": id, "cover": "https://cdn.example.com/a.png"])
        XCTAssertFalse(toolIsError(set), toolText(set))
        let afterSet = await tool("get", ["id": id])
        XCTAssertTrue(toolText(afterSet).contains("cover: https://cdn.example.com/a.png"))

        let bad = await tool("update", ["id": id, "cover": "javascript:alert(1)"])
        XCTAssertTrue(toolIsError(bad))
        let afterBad = await tool("get", ["id": id])
        XCTAssertTrue(toolText(afterBad).contains("cover: https://cdn.example.com/a.png"), "非法值不改原值")

        let cleared = await tool("update", ["id": id, "cover": ""])
        XCTAssertFalse(toolIsError(cleared), toolText(cleared))
        let afterClear = await tool("get", ["id": id])
        XCTAssertFalse(toolText(afterClear).contains("cover:"))
    }

    func testCreateRequiresUrlOrTitle() async {
        let response = await tool("create", [:])
        XCTAssertTrue(toolIsError(response))
        XCTAssertTrue(toolText(response).contains("invalid_params"))
    }

    func testGetNotFoundAndInvalidId() async {
        let notFound = await tool("get", ["id": "deadbeef"])
        XCTAssertTrue(toolIsError(notFound))
        XCTAssertTrue(toolText(notFound).contains("not_found"))

        let invalid = await tool("get", ["id": "zzzz"])
        XCTAssertTrue(toolIsError(invalid))
        XCTAssertTrue(toolText(invalid).contains("invalid_id"))
    }

    func testDeleteRejectsUnknownIdWithoutTrashing() async {
        let response = await tool("delete", ["id": "deadbeef"])
        XCTAssertTrue(toolIsError(response))
        XCTAssertTrue(toolText(response).contains("not_found"))
    }

    func testMoveRejectsUnknownId() async {
        let response = await tool("move", ["id": "deadbeef", "dest_dir": "开发"])
        XCTAssertTrue(toolIsError(response))
        XCTAssertTrue(toolText(response).contains("not_found"))
    }

    func testModernToolErrorUsesIsErrorResult() async {
        let response = await rpc("tools/call", params: [
            "name": "get",
            "arguments": ["id": "zzzz"],
            "_meta": [
                "io.modelcontextprotocol/protocolVersion": "2026-07-28",
                "io.modelcontextprotocol/clientCapabilities": [:],
            ],
        ], id: 21)
        let result = resultDict(response)
        XCTAssertEqual(result["isError"] as? Bool, true)
        XCTAssertEqual(result["resultType"] as? String, "complete")
        XCTAssertTrue(toolText(response).contains("invalid_id"))
    }

    func testListInboxAndTreeReflectState() async {
        _ = await tool("create", ["url": "https://example.com/a", "title": "条目甲"])
        _ = await tool("create", ["title": "纯手录"])
        let inbox = await tool("list_inbox", [:])
        XCTAssertTrue(toolText(inbox).contains("待整理 2 条"))
        let tree = await tool("tree", [:])
        XCTAssertTrue(toolText(tree).contains("待整理） — 2 条"))
    }

    // MARK: about 契约

    func testAboutReturnsManual() async {
        let response = await tool("about", [:])
        XCTAssertNil(response["error"])
        let text = resultDict(response)["content"] as? [[String: Any]]
        let body = (text?.first?["text"] as? String) ?? ""
        XCTAssertTrue(body.contains("整理手册"), "about 必须返回完整手册")
        XCTAssertTrue(body.contains("propose_move"), "about 必须点明拿不准→propose_move")
        XCTAssertTrue(body.contains("## 怎么找东西"), "about 必须写明什么时候看目录、什么时候搜")
    }

    // MARK: 辅助

    private func firstHexId(in text: String) -> String? {
        guard let match = text.firstMatch(of: /`([0-9a-f]{8})`/) else { return nil }
        return String(match.1)
    }
}

// MARK: - move_many 与 list_inbox 翻页（新用例放 extension：类主体已到 type_body_length 上限）

extension WikiMCPServerTests {
    func testMoveManyPartialSuccessMovesWithoutRollback() async throws {
        let created = await tool("create", ["title": "批量归位甲"])
        let id = try XCTUnwrap(firstHexId(in: toolText(created)))
        // 一条成功、一条 id 不存在、一条缺 dest_dir：成功的照常移动，失败的逐条列出
        let response = await tool("move_many", ["moves": [
            ["id": id, "dest_dir": "开发/工具"],
            ["id": "deadbeef", "dest_dir": "开发"],
            ["id": "cafebabe"],
        ]])
        let text = toolText(response)
        XCTAssertFalse(toolIsError(response), text)
        XCTAssertEqual(text.components(separatedBy: "\n").first, "已归位 1 条，失败 2 条。", text)
        XCTAssertTrue(text.contains("deadbeef — not_found"), text)
        XCTAssertTrue(text.contains("cafebabe — invalid_params: 缺少 dest_dir"), text)
        // 成功的那条确实被移动（失败的两条不影响它）：离开了待整理、落在 开发/工具
        let tree = await tool("tree", [:])
        XCTAssertTrue(toolText(tree).contains("工具/ — 1 条"), toolText(tree))
        XCTAssertTrue(toolText(tree).contains("待整理） — 0 条"), toolText(tree))
    }

    func testMoveManyRejectsMalformedMoves() async {
        // moves 不是对象数组、或缺失 → invalid_params，isError
        let notArray = await tool("move_many", ["moves": "开发/工具"])
        XCTAssertTrue(toolIsError(notArray))
        XCTAssertTrue(toolText(notArray).hasPrefix("invalid_params:"), toolText(notArray))
        let missing = await toolText(tool("move_many", [:]))
        XCTAssertTrue(missing.hasPrefix("invalid_params:"), missing)
    }

    func testMoveManyAllFailedIsError() async {
        let response = await tool("move_many", ["moves": [
            ["id": "deadbeef", "dest_dir": "开发"],
            ["id": "cafebabe", "dest_dir": "开发"],
        ]])
        let text = toolText(response)
        XCTAssertTrue(toolIsError(response), text)
        XCTAssertTrue(text.hasPrefix("已归位 0 条，失败 2 条。"), text)
    }

    func testListInboxPagesWithOffset() async {
        for suffix in ["a", "b", "c"] {
            _ = await tool("create", ["url": "https://example.com/page-\(suffix)", "title": "翻页\(suffix)"])
        }
        // offset 0：整份清单，不带翻页提示；负数当 0
        for offset in [0, -5] {
            let text = await toolText(tool("list_inbox", ["offset": offset]))
            XCTAssertTrue(text.contains("待整理 3 条"), text)
            XCTAssertEqual(inboxEntryCount(text), 3, text)
            XCTAssertFalse(text.contains("用 offset 翻页"), text)
        }
        // offset 2：只剩最后 1 条，带翻页提示
        let tail = await toolText(tool("list_inbox", ["offset": 2]))
        XCTAssertEqual(inboxEntryCount(tail), 1, tail)
        XCTAssertTrue(tail.contains("（本页第 3–3 条，共 3 条；用 offset 翻页）"), tail)
    }

    /// list_inbox 清单里的条目行数（每条一行「- `id`」）
    private func inboxEntryCount(_ text: String) -> Int {
        text.components(separatedBy: "\n- `").count - 1
    }
}

// MARK: - tree 带 dir：打开一个目录（2026-12-25）

extension WikiMCPServerTests {
    private func createItem(_ title: String, in dir: String) async {
        let created = await tool("create", ["title": title, "description": "\(title)的一句话"])
        guard dir != "_inbox", let id = firstHexId(in: toolText(created)) else { return }
        _ = await tool("move", ["id": id, "dest_dir": dir])
    }

    func testTreeOpensLeafDirectoryWithOneLiners() async {
        await createItem("甲", in: "开发/数据库")
        await createItem("乙", in: "开发/工具")
        let text = await toolText(tool("tree", ["dir": "开发/数据库"]))
        XCTAssertTrue(text.hasPrefix("开发/数据库/ — 1 条："), text)
        XCTAssertTrue(text.contains("**甲** — 甲的一句话"), text)
        XCTAssertFalse(text.contains("乙"), "只列这个目录里的")
        // 首尾斜杠照样认
        let slashed = await toolText(tool("tree", ["dir": "/开发/数据库/"]))
        XCTAssertEqual(slashed, text)
    }

    func testTreeOpensParentWithSubdirectoriesAndDirectItems() async {
        await createItem("甲", in: "开发/数据库")
        await createItem("丙", in: "开发")
        let text = await toolText(tool("tree", ["dir": "开发"]))
        XCTAssertTrue(text.hasPrefix("开发/ — 2 条（含子目录）："), text)
        XCTAssertTrue(text.contains("- 数据库/ — 1 条"), text)
        XCTAssertTrue(text.contains("直接放在这一层的 1 条："), text)
        XCTAssertTrue(text.contains("**丙**"), text)
        XCTAssertFalse(text.contains("**甲**"), "子目录里的条目要打开子目录才列")
    }

    func testTreeOfParentWithoutDirectItemsPointsToSubdirectory() async {
        await createItem("甲", in: "开发/数据库")
        let text = await toolText(tool("tree", ["dir": "开发"]))
        XCTAssertTrue(text.contains("这一层没有直接放条目"), text)
        XCTAssertTrue(text.contains("如 开发/数据库"), text)
    }

    func testTreeOpensInboxAndPages() async {
        let empty = await tool("tree", ["dir": "_inbox"])
        XCTAssertFalse(toolIsError(empty))
        XCTAssertTrue(toolText(empty).contains("待整理为空"))
        for title in ["甲", "乙", "丙"] {
            await createItem(title, in: "_inbox")
        }
        let tail = await toolText(tool("tree", ["dir": "_inbox", "offset": 2]))
        XCTAssertEqual(inboxEntryCount(tail), 1, tail)
        XCTAssertTrue(tail.contains("（本页第 3–3 条，共 3 条；用 offset 翻页）"), tail)
    }

    func testTreeRejectsUnknownAndEscapingDirectory() async {
        await createItem("甲", in: "开发/数据库")
        // 同前缀的名字不算同一个目录
        let unknown = await tool("tree", ["dir": "开发/数据"])
        XCTAssertTrue(toolIsError(unknown))
        XCTAssertTrue(toolText(unknown).hasPrefix("not_found:"), toolText(unknown))
        let escape = await tool("tree", ["dir": "../别处"])
        XCTAssertTrue(toolIsError(escape))
        XCTAssertTrue(toolText(escape).hasPrefix("invalid_params:"), toolText(escape))
    }
}

// MARK: - Wiki 页（2026-12-01）

extension WikiMCPServerTests {
    func testWikiWriteListReadDeleteRoundTrip() async {
        let empty = await tool("wiki_list", [:])
        XCTAssertFalse(toolIsError(empty))
        XCTAssertTrue(toolText(empty).contains("还没有 Wiki 页"))

        let write = await tool("wiki_write", [
            "title": "Agent 记忆库",
            "summary": "六条路线",
            "body": "## 路线\n\n- [[deadbeef]] 不在库的",
        ])
        XCTAssertFalse(toolIsError(write), toolText(write))
        XCTAssertTrue(toolText(write).contains("已新建 Wiki 页 `agent-记忆库`"))
        XCTAssertTrue(toolText(write).contains("`deadbeef`"), "不在库的编号要提醒 agent")

        let list = await tool("wiki_list", [:])
        XCTAssertTrue(toolText(list).contains("**Agent 记忆库** — 六条路线"))

        let read = await tool("wiki_read", ["slug": "agent-记忆库"])
        XCTAssertTrue(toolText(read).contains("title: \"Agent 记忆库\""))
        XCTAssertTrue(toolText(read).contains("已不在库"))

        let missing = await tool("wiki_read", ["slug": "nope"])
        XCTAssertTrue(toolIsError(missing))
        XCTAssertTrue(toolText(missing).hasPrefix("not_found:"))
    }

    /// wiki_list 只留关键词与产品名：说明里的小节名与结尾的套话不进索引（2026-12-28）
    func testWikiListKeepsKeywordsAndProductNamesOnly() async {
        // 关键词表后的说明整段不进索引；关键词表末尾的「——库里六十多条」也去掉
        XCTAssertEqual(
            WikiMCPTools.indexSummary("待办、日历、番茄钟、习惯打卡——库里六十多条：从人记事到代理替你办"
                + "——库里四十多条按用途归类、对比、怎么选"),
            "待办、日历、番茄钟、习惯打卡"
        )
        // 说明里的产品名接在后面：带空格的算一个，关键词表里已有的不重复
        XCTAssertEqual(
            WikiMCPTools.indexSummary("阅读器、漫画、RSS、稍后读、calibre：安卓网文（legado、Book's Story）、"
                + "Tachiyomi 系（Mihon、Aniyomi）、calibre 的替代，按用途归类、对比、怎么选"),
            "阅读器、漫画、RSS、稍后读、calibre：legado、Book's Story、Tachiyomi、Mihon、Aniyomi"
        )
        // 斜杠连写的几个只留关键词表没列过的；Mac、AI 这类只说明平台的词不算名字；型号字母不跟在名字后面
        XCTAssertEqual(
            WikiMCPTools.indexSummary("即时通讯、Signal、Telegram、离网通信：Signal/Telegram/Matrix 客户端谱系、"
                + "Mac 与 AI 的原生替身、CleanShot X 替代"),
            "即时通讯、Signal、Telegram、离网通信：Matrix、CleanShot"
        )
        // 斜杠是名字一部分的整个留着（apple/container）；Windows/Linux 这种只是说明平台
        XCTAssertEqual(
            WikiMCPTools.indexSummary("虚拟机、microVM、沙箱、容器：Mac 上跑 Windows/Linux 的虚拟机（UTM、apple/container）"),
            "虚拟机、microVM、沙箱、容器：UTM、apple/container"
        )
        // 关键词表太短的页，说明本身就是关键词，只去掉结尾的套话
        XCTAssertEqual(
            WikiMCPTools.indexSummary("终端这一年长出了什么：给编码代理当驾驶舱的原生终端、会话不死的复用器"
                + "——库里 40 多条按形态归类、对比、怎么选"),
            "终端这一年长出了什么：给编码代理当驾驶舱的原生终端、会话不死的复用器"
        )
        XCTAssertEqual(WikiMCPTools.indexSummary("六条路线"), "六条路线")

        let write = await tool("wiki_write", [
            "title": "待办与日历",
            "summary": "待办、日历、番茄钟、习惯打卡、任务 MCP：代理替你办（Morgen、Things、LayerPx）与其余做法"
                + "——库里四十多条按用途归类、对比、怎么选",
            "body": "正文",
        ])
        XCTAssertFalse(toolIsError(write), toolText(write))
        let list = await tool("wiki_list", [:])
        XCTAssertTrue(toolText(list).contains("**待办与日历** — 待办、日历、番茄钟、习惯打卡、任务 MCP：Morgen、Things、LayerPx（更新于"), toolText(list))
        let read = await tool("wiki_read", ["slug": "待办与日历"])
        XCTAssertTrue(toolText(read).contains("summary: \"待办、日历、番茄钟、习惯打卡、任务 MCP：代理替你办"), "wiki_read 仍是完整摘要")
    }

    func testWikiWriteRequiresTitleAndBody() async {
        let response = await tool("wiki_write", ["title": "只有标题"])
        XCTAssertTrue(toolIsError(response))
        XCTAssertTrue(toolText(response).hasPrefix("invalid_params:"))
    }

    func testAboutExplainsTheWikiLayer() async {
        let response = await tool("about", [:])
        XCTAssertTrue(toolText(response).contains("## Wiki 层"))
    }
}

// MARK: - update 的 body（正文整体替换）

extension WikiMCPServerTests {
    /// agent 整理 GitHub / PH 条目时把四行摘要写在正文顶部、整篇写回；只传有约束的字段也照常生效
    func testUpdateReplacesBody() async throws {
        let created = await tool("create", ["title": "正文更新", "body": "旧正文"])
        let id = try XCTUnwrap(firstHexId(in: toolText(created)))

        let replaced = await tool("update", ["id": id, "body": "一句话:新\n\n---\n\n## README\n\n正文"])
        XCTAssertFalse(toolIsError(replaced), toolText(replaced))
        XCTAssertTrue(toolText(replaced).contains("body"), "回复里列出改了 body")
        let after = await toolText(tool("get", ["id": id]))
        XCTAssertTrue(after.contains("一句话:新"), after)
        XCTAssertTrue(after.contains("## README"), after)
        XCTAssertFalse(after.contains("旧正文"), after)

        // 只给一个有约束的字段（starred）：不带的字段保持原值
        let starred = await tool("update", ["id": id, "starred": true])
        XCTAssertFalse(toolIsError(starred), toolText(starred))
        let afterStar = await toolText(tool("get", ["id": id]))
        XCTAssertTrue(afterStar.contains("starred: true"), afterStar)
        XCTAssertTrue(afterStar.contains("一句话:新"), "正文没被带掉")
    }
}

/// 抓取桩：固定可解析产物；网络行为归 MetadataFetcherTests。
private struct StubMCPFetcher: MetadataFetching {
    func fetch(_ url: URL) async throws -> FetchedMetadata {
        FetchedMetadata(
            title: "Ghostty",
            siteName: url.host,
            faviconData: nil,
            description: "GPU 终端"
        )
    }
}
