import AppKit
@testable import Curator
import XCTest

// MARK: - 统一收录入口（行为变更：不再按剪贴板静默直收）

/// 口径：工具栏＋/⌘⇧C/热键一律 requestBegin 开浮层——剪贴板 http(s)（含裸域名）
/// 预填 seed、可全选替换、可取消；显式 seed 覆盖剪贴板。拖拽/扩展通道直收不受影响。
@MainActor final class QuickCaptureEntryTests: XCTestCase {
    private var savedClipboard: String?

    override func setUp() async throws {
        try await super.setUp()
        savedClipboard = NSPasteboard.general.string(forType: .string)
    }

    override func tearDown() async throws {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        if let savedClipboard {
            pasteboard.setString(savedClipboard, forType: .string)
        }
        try await super.tearDown()
    }

    private func setClipboard(_ text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }

    /// 热键入口：剪贴板是链接时不再静默落库，行为恒定 = 激活 + 开浮层 + 预填。
    func testHotkeyTriggerAlwaysOpensPanelWithPrefill() {
        setClipboard("https://example.com/a")
        let quickCapture = QuickCaptureCenter()
        let trigger = CuratorApp.makeHotkeyTrigger(
            presenter: MainWindowPresenter(),
            quickCapture: quickCapture
        )

        XCTAssertFalse(quickCapture.isPresented)
        trigger()
        XCTAssertTrue(quickCapture.isPresented)
        XCTAssertEqual(quickCapture.seed, "https://example.com/a")
    }

    /// 剪贴板无链接：同样开浮层，seed 为空（手动输入路径不被剪贴板劫持）。
    func testHotkeyTriggerOpensPanelWithoutClipboardLink() {
        setClipboard("只是普通文本，不是链接")
        let quickCapture = QuickCaptureCenter()
        CuratorApp.makeHotkeyTrigger(
            presenter: MainWindowPresenter(),
            quickCapture: quickCapture
        )()

        XCTAssertTrue(quickCapture.isPresented)
        XCTAssertEqual(quickCapture.seed, "")
    }

    /// 裸域名预填补全为绝对 https URL（URLFixup 口径）。
    func testRequestBeginPrefillsBareDomainAsHTTPS() {
        setClipboard("github.com/a/b")
        let quickCapture = QuickCaptureCenter()
        quickCapture.requestBegin()

        XCTAssertTrue(quickCapture.isPresented)
        XCTAssertEqual(quickCapture.seed, "https://github.com/a/b")
    }

    /// 显式 seed 优先于剪贴板。
    func testRequestBeginExplicitSeedOverridesClipboard() {
        setClipboard("https://example.com/x")
        let quickCapture = QuickCaptureCenter()
        quickCapture.requestBegin(seed: "https://other.example/y")

        XCTAssertEqual(quickCapture.seed, "https://other.example/y")
    }
}
