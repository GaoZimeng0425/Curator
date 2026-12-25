@testable import Curator
import XCTest

// MARK: - 搜索词比对：按字节比的结果要与「转小写后逐字比」一致

final class SearchTermTests: XCTestCase {
    func testIgnoresCaseOnBothSides() {
        XCTAssertTrue(SearchTerm("SandBox").occurs(in: "a sandbox b"))
        XCTAssertTrue(SearchTerm("sandbox").occurs(in: "A SANDBOX B"))
        XCTAssertEqual(SearchTerm("SandBox").text, "sandbox")
    }

    func testFindsTermAtEdgesAndAfterPartialMatch() {
        XCTAssertTrue(SearchTerm("沙箱").occurs(in: "沙箱逃逸"), "在开头")
        XCTAssertTrue(SearchTerm("沙箱").occurs(in: "浏览器沙箱"), "在结尾")
        XCTAssertTrue(SearchTerm("沙箱").occurs(in: "沙沙箱"), "前一个字先对上一半")
        XCTAssertTrue(SearchTerm("aab").occurs(in: "aaab"), "重叠的前缀")
    }

    func testMissesWhenAbsentTruncatedOrLonger() {
        XCTAssertFalse(SearchTerm("沙箱").occurs(in: "沙子和箱子"))
        XCTAssertFalse(SearchTerm("沙箱").occurs(in: "一片沙"), "只有前半个词")
        XCTAssertFalse(SearchTerm("sandbox").occurs(in: "sand"), "词比文字长")
        XCTAssertFalse(SearchTerm("a").occurs(in: ""))
    }

    /// 只折叠 A-Z：紧挨着字母表的符号差 0x20 也不是同一个字
    func testDoesNotFoldSymbolsNextToLetters() {
        XCTAssertFalse(SearchTerm("{").occurs(in: "["))
        XCTAssertFalse(SearchTerm("`").occurs(in: "@"))
    }

    /// 带大小写的非 ASCII 字母、有多种等价写法的字：字节不同也要认得
    func testKeepsUnicodeCaseAndEquivalence() {
        XCTAssertTrue(SearchTerm("café").occurs(in: "CAFÉ"))
        XCTAssertTrue(SearchTerm("café").occurs(in: "cafe\u{301}"), "é 写成 e 加重音符")
        XCTAssertTrue(SearchTerm("москва").occurs(in: "МОСКВА"))
        XCTAssertTrue(SearchTerm("ａ").occurs(in: "Ａ"), "全角字母")
        XCTAssertTrue(SearchTerm("が").occurs(in: "か\u{3099}"), "が 写成 か 加浊点")
    }

    func testAgreesWithLowercasedContains() {
        let texts = [
            "GPU 虚拟机里的 Sandbox，隔离靠 KVM", "容器 ≠ 虚拟机", "github.com/Foo/Bar-Baz", "C++ 与 Rust", "한국어 문서", "Straße", "",
        ]
        let terms = ["虚拟机", "sandbox", "机里的 s", "foo/bar", "c++", "한국", "ß", "≠", "，", "kvm", "没有这个词"]
        for text in texts {
            for term in terms {
                XCTAssertEqual(
                    SearchTerm(term).occurs(in: text), text.lowercased().contains(term),
                    "「\(term)」在「\(text)」里"
                )
            }
        }
    }

    func testBackgroundSearchMatchesFiltered() async {
        let items = [("甲", "谈沙箱"), ("沙箱", ""), ("乙", "无关")].map { title, body in
            WikiItem(id: title, title: title, type: .product, body: body)
        }
        let found = await WikiQuery.search(items, query: "沙箱")
        XCTAssertEqual(found.map(\.id), ["沙箱", "甲"])
        XCTAssertEqual(found, WikiQuery.filtered(items, scope: .all, query: "沙箱"))
    }
}
