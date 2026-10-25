import XCTest
@testable import Curator

// MARK: - URL 归一化

@MainActor final class URLNormalizerTests: XCTestCase {
    func testNormalize() {
        XCTAssertEqual(URLNormalizer.key("https://github.com/localsend/localsend"), "github.com/localsend/localsend")
        XCTAssertEqual(URLNormalizer.key("https://www.producthunt.com/products/dev-tv/"), "producthunt.com/products/dev-tv")
        XCTAssertEqual(URLNormalizer.key("http://GitHub.com/RustDesk/RustDesk.git"), "github.com/rustdesk/rustdesk")
        XCTAssertEqual(URLNormalizer.key("https://github.com/a/alpha/"), "github.com/a/alpha")
    }
}

// MARK: - 解析器

@MainActor final class DailyReportParserTests: XCTestCase {
    private func fixture(_ name: String) throws -> String {
        let url = Bundle(for: DailyReportParserTests.self).url(forResource: name, withExtension: "md")
        return try String(contentsOf: try XCTUnwrap(url), encoding: .utf8)
    }

    func testMacOSReport() throws {
        let text = try fixture("macos-2026-09-24")
        let entries = DailyReportParser.parse(markdown: text, fileName: "2026-09-24.md", source: .macOS)

        XCTAssertEqual(entries.count, 3)
        XCTAssertEqual(Set(entries.map(\.primaryURL)).count, 3)

        let crisp = try XCTUnwrap(entries.first { $0.name == "Crisp" })
        XCTAssertEqual(crisp.primaryURL, "https://github.com/didriksg/Crisp")
        XCTAssertEqual(crisp.githubURL, "https://github.com/didriksg/Crisp")
        XCTAssertEqual(crisp.starValue, 1_900)
        XCTAssertEqual(crisp.starDisplay, "1.9k")
        XCTAssertEqual(crisp.lastUpdated, "2026-09-23")
        XCTAssertEqual(crisp.tagline, #""macOS 藏起来的显示器控制",免费开源的 BetterDisplay 平替"#)
        XCTAssertEqual(crisp.oneLiner, "macOS 藏起来的显示器控制,一个免费菜单栏应用全给你")
        XCTAssertNotNil(crisp.summary)
        XCTAssertNotNil(crisp.highlights)
        XCTAssertNotNil(crisp.recentActivity)
        XCTAssertNotNil(crisp.whyFollow)
        XCTAssertNil(crisp.collectorNote)
        XCTAssertEqual(crisp.tags, ["菜单栏", "开源替代", "高速增长", "原生Swift", "MIT"])
        XCTAssertEqual(crisp.collectedLabel, "09-24")

        let thaw = try XCTUnwrap(entries.first { $0.name == "Thaw" })
        XCTAssertEqual(thaw.starValue, 11_500)
        XCTAssertEqual(thaw.starDisplay, "11.5k")

        let vchewing = try XCTUnwrap(entries.first { $0.name == "vChewing" })
        XCTAssertNotNil(vchewing.collectorNote)
        XCTAssertEqual(vchewing.starValue, 616)
        XCTAssertEqual(vchewing.tags.last, "MulanPSL")
    }

    func testAndroidReport() throws {
        let text = try fixture("android-2026-09-29")
        let entries = DailyReportParser.parse(markdown: text, fileName: "2026-09-29.md", source: .android)

        XCTAssertEqual(entries.count, 7)

        let rustdesk = try XCTUnwrap(entries.first { $0.name == "RustDesk" })
        XCTAssertEqual(rustdesk.primaryURL, "https://github.com/rustdesk/rustdesk")
        XCTAssertEqual(rustdesk.starValue, 124_700)
        XCTAssertEqual(rustdesk.lastUpdated, "2026-09-28")
        XCTAssertTrue(rustdesk.oneLiner?.contains("自托管远程桌面") == true)
        XCTAssertEqual(rustdesk.tags.first, "远程桌面")
        XCTAssertEqual(rustdesk.collectedLabel, "09-29")

        let bibi = try XCTUnwrap(entries.first { $0.name == "BiBi Keyboard" })
        XCTAssertEqual(bibi.starValue, 807)
    }

    func testProductHuntReport() throws {
        let text = try fixture("ph-2026-09-27")
        let entries = DailyReportParser.parse(markdown: text, fileName: "2026-09-27.md", source: .productHunt)

        XCTAssertEqual(entries.count, 5)

        let pixverse = try XCTUnwrap(entries.first { $0.name == "PixVerse R2" })
        XCTAssertEqual(pixverse.primaryURL, "https://www.producthunt.com/products/pixverse-r2")
        XCTAssertEqual(pixverse.votes, 372)
        XCTAssertEqual(pixverse.pricing, "Free")
        XCTAssertEqual(pixverse.websiteURL, "https://world.pixverse.video/home")
        XCTAssertNil(pixverse.githubURL)
        XCTAssertNil(pixverse.starValue)
        XCTAssertEqual(pixverse.tags, ["AI", "音视频", "游戏"])

        let quiver = try XCTUnwrap(entries.first { $0.name == "Quiver GTM" })
        XCTAssertNil(quiver.pricing) // "—" 不算定价

        let devtv = try XCTUnwrap(entries.first { $0.name == "DEV·TV" })
        XCTAssertEqual(devtv.githubURL, "https://github.com/shouvik12")
        XCTAssertEqual(devtv.websiteURL, "https://shouvik12.github.io/devtv/")
        XCTAssertEqual(devtv.votes, 154)
        XCTAssertEqual(devtv.pricing, "Free(MIT)")
    }

    func testEdgeCases() throws {
        let text = try fixture("edge-cases")
        let entries = DailyReportParser.parse(markdown: text, fileName: "2026-09-01.md", source: .macOS)

        // 尾斜杠 URL:表格行与详情段合并为一条
        XCTAssertEqual(entries.count, 2)

        let alpha = try XCTUnwrap(entries.first { $0.name == "Alpha" })
        XCTAssertEqual(alpha.key, "github.com/a/alpha")
        XCTAssertEqual(alpha.starValue, 1_200)
        XCTAssertEqual(alpha.highlights, "全角冒号的值")
        // 详情段标签覆盖表格标签
        XCTAssertEqual(alpha.tags, ["工具", "全角冒号测试"])
        XCTAssertNil(alpha.collectorNote)

        let beta = try XCTUnwrap(entries.first { $0.name == "Beta" })
        XCTAssertEqual(beta.key, "github.com/beta/beta")
        XCTAssertEqual(beta.oneLiner, "www 前缀与 .git 后缀")
    }

    func testOldMacOSReport() throws {
        // 旧格式:标题不带链接、无速览表、无标签行,URL 从「仓库」字段回填
        let text = try fixture("macos-old-2026-08-23")
        let entries = DailyReportParser.parse(markdown: text, fileName: "2026-08-23.md", source: .macOS)

        XCTAssertEqual(entries.count, 2)
        let aero = try XCTUnwrap(entries.first { $0.name == "AeroSpace" })
        XCTAssertEqual(aero.primaryURL, "https://github.com/nikitabobko/AeroSpace")
        XCTAssertEqual(aero.githubURL, "https://github.com/nikitabobko/AeroSpace")
        XCTAssertEqual(aero.tagline, "i3 风格平铺式窗口管理器")
        XCTAssertEqual(aero.starValue, 22_600)
        XCTAssertEqual(aero.tags, [])
        XCTAssertNil(aero.oneLiner)
        XCTAssertEqual(aero.collectedLabel, "08-23")

        let yap = try XCTUnwrap(entries.first { $0.name == "yap" })
        XCTAssertNil(yap.starValue)
        XCTAssertNotNil(yap.summary)
    }

    func testStarParsing() {
        XCTAssertEqual(DailyReportParser.parseStar("约 11.5k(括号)")?.value, 11_500)
        XCTAssertEqual(DailyReportParser.parseStar("616")?.value, 616)
        XCTAssertEqual(DailyReportParser.parseStar("124.7k")?.display, "124.7k")
        XCTAssertNil(DailyReportParser.parseStar("无数字"))
    }
}

// MARK: - 归并

@MainActor final class LibraryBuilderTests: XCTestCase {
    private func makeEntry(
        name: String, url: String, source: Source, fileName: String,
        githubURL: String? = nil, starValue: Double? = nil, votes: Int? = nil,
        tags: [String] = [], oneLiner: String? = nil
    ) -> ProjectEntry {
        ProjectEntry(
            source: source, name: name, primaryURL: url, githubURL: githubURL,
            websiteURL: nil, tagline: nil, oneLiner: oneLiner, starDisplay: nil,
            starValue: starValue, lastUpdated: nil, votes: votes, pricing: nil,
            summary: nil, highlights: nil, recentActivity: nil, collectorNote: nil,
            whyFollow: nil, tags: tags,
            collectedDate: ProjectEntry.date(fromFileName: fileName), fileName: fileName
        )
    }

    func testCrossSourceMergeByPrimaryURL() {
        let entries = [
            makeEntry(name: "LocalSend", url: "https://github.com/localsend/localsend", source: .macOS, fileName: "2026-09-10.md"),
            makeEntry(name: "LocalSend", url: "https://github.com/localsend/localsend/", source: .android, fileName: "2026-09-30.md"),
        ]
        let projects = LibraryBuilder.buildProjects(from: entries)
        XCTAssertEqual(projects.count, 1)
        XCTAssertEqual(projects[0].entries.count, 2)
        XCTAssertEqual(projects[0].sources, [.macOS, .android])
        XCTAssertEqual(projects[0].key, "github.com/localsend/localsend")
        XCTAssertEqual(projects[0].firstCollected, projects[0].entries[0].collectedDate)
    }

    func testGitHubAliasMerge() {
        let entries = [
            makeEntry(name: "Saber", url: "https://github.com/adwsv/Saber", source: .macOS, fileName: "2026-09-01.md"),
            makeEntry(
                name: "Saber", url: "https://www.producthunt.com/products/saber",
                source: .productHunt, fileName: "2026-09-27.md",
                githubURL: "https://github.com/adwsv/Saber", votes: 200
            ),
        ]
        let projects = LibraryBuilder.buildProjects(from: entries)
        XCTAssertEqual(projects.count, 1)
        XCTAssertEqual(projects[0].entries.count, 2)
        XCTAssertTrue(projects[0].keys.contains("producthunt.com/products/saber"))
        XCTAssertEqual(projects[0].votes, 200)
        // 规范 key 与扫描顺序无关
        XCTAssertEqual(projects[0].key, "github.com/adwsv/saber")
    }

    func testNoMergeForUnrelatedProjects() {
        let entries = [
            makeEntry(name: "A", url: "https://github.com/x/a", source: .macOS, fileName: "2026-09-01.md"),
            makeEntry(name: "B", url: "https://github.com/x/b", source: .android, fileName: "2026-09-02.md"),
        ]
        XCTAssertEqual(LibraryBuilder.buildProjects(from: entries).count, 2)
    }
}

// MARK: - 查询

@MainActor final class LibraryQueryTests: XCTestCase {
    private var states: UserStateStore!
    private var projects: [Project]!

    override func setUp() async throws {
        try await super.setUp()
        states = UserStateStore(inMemory: true)
        let entries = [
            entry("Alpha", "https://github.com/a/alpha", .macOS, "2026-09-20.md", star: 1_000, tags: ["工具", "MIT"]),
            entry("Beta", "https://github.com/b/beta", .android, "2026-09-25.md", star: 500, tags: ["测试"]),
            entry("Gamma", "https://www.producthunt.com/products/gamma", .productHunt, "2026-09-30.md", votes: 300, tags: ["AI"]),
        ]
        projects = LibraryBuilder.buildProjects(from: entries)
    }

    private func entry(_ name: String, _ url: String, _ source: Source, _ fileName: String,
                       star: Double? = nil, votes: Int? = nil, tags: [String]) -> ProjectEntry {
        ProjectEntry(
            source: source, name: name, primaryURL: url, githubURL: nil,
            websiteURL: nil, tagline: nil, oneLiner: "\(name) 的一句话介绍", starDisplay: nil,
            starValue: star, lastUpdated: nil, votes: votes, pricing: nil,
            summary: nil, highlights: nil, recentActivity: nil, collectorNote: nil,
            whyFollow: nil, tags: tags,
            collectedDate: ProjectEntry.date(fromFileName: fileName), fileName: fileName
        )
    }

    private func query(_ section: LibrarySection, search: String = "", tag: String? = nil, sort: ProjectSortOrder = .latest) -> [Project] {
        LibraryQuery.projects(section: section, projects: projects, states: states, search: search, tag: tag, sort: sort)
    }

    func testInboxMembership() {
        XCTAssertEqual(LibraryQuery.inboxCount(projects, states: states), 3)
        states.setStatus(.wantToTry, for: projects[0].key)
        XCTAssertEqual(LibraryQuery.inboxCount(projects, states: states), 2)
        // 默认按收录时间倒序:Gamma(09-30) 在 Beta(09-25) 前
        XCTAssertEqual(query(.inbox).map(\.name), ["Gamma", "Beta"])

        // 忽略也出收件箱;清除状态后不回收件箱
        states.markTriaged(projects[1].key)
        XCTAssertEqual(query(.inbox).map(\.name), ["Gamma"])
        states.setStatus(.inUse, for: projects[1].key)
        states.clearStatus(for: projects[1].key)
        XCTAssertEqual(query(.inbox).map(\.name), ["Gamma"])
    }

    func testSectionFilters() {
        XCTAssertEqual(query(.all).count, 3)
        XCTAssertEqual(query(.source(.macOS)).map(\.name), ["Alpha"])
        XCTAssertEqual(query(.source(.productHunt)).map(\.name), ["Gamma"])
        XCTAssertEqual(query(.tag("工具")).map(\.name), ["Alpha"])
        XCTAssertEqual(query(.tag("AI")).map(\.name), ["Gamma"])
        states.setStatus(.dropped, for: projects[2].key)
        XCTAssertEqual(query(.status(.dropped)).map(\.name), ["Gamma"])
        states.toggleFavorite(projects[0].key)
        XCTAssertEqual(query(.favorites).map(\.name), ["Alpha"])
    }

    func testSearch() {
        XCTAssertEqual(query(.all, search: "gamma").map(\.name), ["Gamma"])
        XCTAssertEqual(query(.all, search: "一句话").count, 3)
        states.setNote("装完体验不错", for: projects[0].key)
        XCTAssertEqual(query(.all, search: "体验不错").map(\.name), ["Alpha"])
    }

    func testTagFilterAndCounts() {
        XCTAssertEqual(query(.all, tag: "工具").map(\.name), ["Alpha"])
        let counts = LibraryQuery.tagCounts(projects)
        XCTAssertEqual(counts.first?.tag, "AI") // 频次并列时按字母序,"AI" 排最前
        XCTAssertTrue(counts.contains { $0.tag == "MIT" && $0.count == 1 })
    }

    func testSortOrders() {
        XCTAssertEqual(query(.all, sort: .latest).first?.name, "Gamma")
        XCTAssertEqual(query(.all, sort: .popularity).map(\.name), ["Alpha", "Beta", "Gamma"])
        XCTAssertEqual(query(.all, sort: .name).map(\.name), ["Alpha", "Beta", "Gamma"])
    }

    func testInboxVisitListKeepsReadItems() {
        // 回归:浏览期点击(标记已读)后,行必须留在列表里——
        // 快照是唯一成员来源,绝不能先按未读过滤再交快照
        let snapshot = [projects[1].key, projects[0].key]  // 进入时:Beta 在前
        states.markTriaged(projects[1].key)  // 点开 Beta

        let list = LibraryQuery.inboxVisitList(
            snapshot: snapshot, projects: projects, states: states
        )
        XCTAssertEqual(list.map(\.name), ["Beta", "Alpha"], "已读的 Beta 必须留在原位")

        let searched = LibraryQuery.inboxVisitList(
            snapshot: snapshot, projects: projects, states: states, search: "alpha"
        )
        XCTAssertEqual(searched.map(\.name), ["Alpha"])
    }
}

// MARK: - 用户状态库

@MainActor final class UserStateStoreTests: XCTestCase {
    func testStatusLifecycle() {
        let store = UserStateStore(inMemory: true)
        XCTAssertFalse(store.isTriaged("k1"))

        store.setStatus(.wantToTry, for: "k1")
        XCTAssertEqual(store.status("k1"), .wantToTry)
        XCTAssertTrue(store.isTriaged("k1"))

        store.setStatus(.inUse, for: "k1")
        XCTAssertEqual(store.status("k1"), .inUse)

        store.clearStatus(for: "k1")
        XCTAssertNil(store.status("k1"))
        XCTAssertTrue(store.isTriaged("k1")) // 清状态不回收件箱
    }

    func testFavoriteAndNote() {
        let store = UserStateStore(inMemory: true)
        store.toggleFavorite("k2")
        XCTAssertTrue(store.isFavorite("k2"))
        XCTAssertTrue(store.isTriaged("k2")) // 收藏即视为已审

        store.setNote("note v1", for: "k2")
        XCTAssertEqual(store.state("k2")?.note, "note v1")
        store.setNote("note v2", for: "k2")
        XCTAssertEqual(store.state("k2")?.note, "note v2")
    }

    func testViewMarksTriaged() {
        // 邮件契约:点开即已阅离箱,状态是可选第二步
        let model = AppModel()
        let states = UserStateStore(inMemory: true)
        model.view("k9", states: states)
        XCTAssertEqual(model.selectedKey, "k9")
        XCTAssertTrue(states.isTriaged("k9"))
        XCTAssertNil(states.status("k9"))
        // 重复点开不重复写
        model.view("k9", states: states)
        XCTAssertTrue(states.isTriaged("k9"))
    }

    func testMarkUnread() {
        // 标为未读:下次进入收件箱重新出现,状态保留
        let store = UserStateStore(inMemory: true)
        store.setStatus(.wantToTry, for: "k1")
        store.markUnread("k1")
        XCTAssertFalse(store.isTriaged("k1"))
        XCTAssertEqual(store.status("k1"), .wantToTry)
        // 从未处理过的项目标未读是 no-op
        store.markUnread("k-ghost")
        XCTAssertFalse(store.isTriaged("k-ghost"))
    }
}
