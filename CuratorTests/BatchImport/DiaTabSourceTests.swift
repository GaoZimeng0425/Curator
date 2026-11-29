@testable import Curator
import XCTest

// MARK: - Dia 实时 tab 脚本输出解析（批量收录来源）

/// 只钉纯解析面：真实读取要 Dia 在运行 + 自动化授权，进测试只会产出环境红。
@MainActor
final class DiaTabSourceTests: XCTestCase {
    private let separator = "\u{1}"

    private func line(_ fields: String...) -> String {
        fields.joined(separator: separator)
    }

    func testParseReadsProfilesAndTabs() {
        let output = [
            line("P", "Develop"),
            line("T", "id-1", "1", "https://example.com/a", "标题 A"),
            line("T", "id-2", "0", "https://example.com/b", "标题 B"),
            line("P", "Work"),
            line("T", "id-3", "0", "https://example.com/c", "标题 C"),
        ].joined(separator: "\n")

        let tabs = DiaScripting.parse(output)

        XCTAssertEqual(tabs.map(\.id), ["id-1", "id-2", "id-3"])
        XCTAssertEqual(tabs.map(\.profile), ["Develop", "Develop", "Work"])
        XCTAssertEqual(tabs.map(\.isPinned), [true, false, false])
        XCTAssertEqual(tabs[0].candidate.sourceTag, "Dia/Develop", "来源标签按 Profile 记")
        XCTAssertEqual(tabs[2].candidate.url, "https://example.com/c")
        XCTAssertEqual(tabs[2].candidate.title, "标题 C")
    }

    func testLineBreakInTitleIsFoldedBack() {
        // 标题里的换行会顶出一行不以记录头开头的内容：并回上一条的标题
        let output = [
            line("P", "Develop"),
            line("T", "id-1", "0", "https://example.com/a", "标题上半"),
            "标题下半",
            line("T", "id-2", "0", "https://example.com/b", "标题 B"),
        ].joined(separator: "\n")

        let tabs = DiaScripting.parse(output)

        XCTAssertEqual(tabs.count, 2, "续行不是新记录")
        XCTAssertEqual(tabs[0].title, "标题上半 标题下半")
        XCTAssertEqual(tabs[1].url, "https://example.com/b", "续行不影响后面记录的字段")
    }

    func testEmptyLinesAreSkipped() {
        let output = "\n" + line("P", "Develop") + "\n\n" + line("T", "id-1", "0", "https://example.com/a", "标题") + "\n"

        XCTAssertEqual(DiaScripting.parse(output).count, 1)
    }

    func testSeparatorInsideTitleIsKept() {
        // 标题放最后一个字段且只切前四刀：标题里混进分隔符也不会串字段
        let output = line("P", "Develop") + "\n" + line("T", "id-1", "0", "https://example.com/a", "标题") + separator + "带分隔符"

        let tabs = DiaScripting.parse(output)

        XCTAssertEqual(tabs[0].url, "https://example.com/a")
        XCTAssertEqual(tabs[0].title, "标题" + separator + "带分隔符")
    }

    func testScriptOnlyReads() {
        // 读取不该有副作用：只寻址 Dia、批量读属性，不出现任何会改动浏览器的命令
        XCTAssertTrue(DiaScripting.script.contains("tell application id \"\(DiaScripting.bundleID)\""))
        XCTAssertTrue(DiaScripting.script.contains("of every tab of profile j of w"), "走 profiles：window.tabs 只含当前激活的 Profile")
        for forbidden in ["close ", "move ", "focus", "execute", "set URL", "set title"] {
            XCTAssertFalse(DiaScripting.script.contains(forbidden), "脚本不该出现写操作：\(forbidden)")
        }
    }

    func testScriptUsesInvisibleSeparatorInsteadOfTabKeyword() {
        // tell 块里 `tab` 是 Dia 字典的类名而不是制表符（2026-11-27 实测）
        XCTAssertTrue(DiaScripting.script.contains("set sep to character id 1"))
        XCTAssertFalse(DiaScripting.script.contains("& tab &"))
    }
}
