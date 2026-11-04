import XCTest

// MARK: - 可访问性 audit（NFR6.1 自动层，macOS 口径）

/// 偏差说明：XCUITest 的 performAccessibilityAudit 是 iOS 家族 API，
/// macOS 的 XCTest 模块没有该成员（SDK swiftinterface 实查）。自动层降级为
/// 「标签/命中区/可操作控件」走查（AccessibilityAuditLite）：逐元素检查
/// 可操作控件有可读标签、命中区非零——VoiceOver 对比度/动态字体走查保留在
/// 双层验收的人工层（NFR6.1 的另一半），本文件承载可自动化的那一半。
/// 住在 UI 测试束：XCUIApplication 只能从这里启动宿主应用。
final class GalleryAccessibilityAuditTests: XCTestCase {
    override func setUp() async throws {
        try await super.setUp()
        continueAfterFailure = false
    }

    private func launchAuditedScene(
        detail: Bool = false,
        capture: Bool = false,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws -> XCUIElement {
        let app = XCUIApplication()
        app.launchArguments = ["--curator-gallery-audit"]
        if detail {
            app.launchArguments.append("--curator-open-detail")
        }
        if capture {
            app.launchArguments.append("--curator-open-capture")
        }
        app.launch()

        let window = app.windows.firstMatch
        XCTAssertTrue(window.waitForExistence(timeout: 15), "主窗口未出现", file: file, line: line)
        // 样本注入发生在启动 task（150ms 延迟后）；等卡片出现即数据就绪
        let card = app.descendants(matching: .any)["gallery-item-card"].firstMatch
        XCTAssertTrue(
            card.waitForExistence(timeout: 10),
            "画廊卡片未出现——audit 需要真实内容才有意义", file: file, line: line
        )
        return window
    }

    /// 主场景：侧栏/工具栏/网格全量 audit。
    func testMainSceneAccessibilityAudit() throws {
        let window = try launchAuditedScene()
        try AccessibilityAuditLite.assertNoIssues(in: window)
    }

    /// 详情浮层：变体内容 + MarkBar/TechComboEditor 控件 audit。
    func testDetailOverlayAccessibilityAudit() throws {
        let window = try launchAuditedScene(detail: true)
        let overlay = window.descendants(matching: .any)["gallery-detail-overlay"].firstMatch
        XCTAssertTrue(overlay.waitForExistence(timeout: 10), "详情浮层未出现")
        try AccessibilityAuditLite.assertNoIssues(in: window)
    }

    /// 收录面板：输入/类型下拉/可选字段/提交按钮 audit。
    func testCapturePanelAccessibilityAudit() throws {
        let window = try launchAuditedScene(capture: true)
        let panel = window.descendants(matching: .any)["gallery-capture-panel"].firstMatch
        XCTAssertTrue(panel.waitForExistence(timeout: 10), "收录面板未出现")
        try AccessibilityAuditLite.assertNoIssues(in: window)
    }

    /// 搜索收窄空态 + 清除出口（AC3.2.2 端到端）：无命中空态必须带
    /// 「清除全部筛选」出口；顺带覆盖 TriStateView 空态分支与防抖后的派生。
    func testSearchNarrowingEmptyStateOffersClearExit() throws {
        let window = try launchAuditedScene()
        // 标签定位（「搜索资料库」）：identifier 挂在外层容器上，TextField 本体以标签为准
        let searchField = window.textFields.matching(
            NSPredicate(format: "label CONTAINS %@", "搜索")
        ).firstMatch
        XCTAssertTrue(searchField.waitForExistence(timeout: 10), "搜索框未出现")
        searchField.click()
        searchField.typeText("zzqqxx-nonexistent-term")

        let emptyState = window.descendants(matching: .any)["gallery-tristate-empty"].firstMatch
        XCTAssertTrue(
            emptyState.waitForExistence(timeout: 5),
            "无命中搜索应落到空态（防抖 50ms 后派生）"
        )
        try AccessibilityAuditLite.assertNoIssues(in: window)

        // 标签定位优先：macOS XCUI 下 Button 的 identifier 不总是透出，label 稳定
        let clearButton = window.buttons.matching(
            NSPredicate(format: "label == %@", "清除全部筛选")
        ).firstMatch
        XCTAssertTrue(clearButton.waitForExistence(timeout: 5), "空态必须带清除全部筛选出口")
        clearButton.click()
        let card = window.descendants(matching: .any)["gallery-item-card"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5), "清除筛选后应回到内容态")
    }

    /// 设计图分区（u5 瀑布流 + 大图浮层）：卡片/操作条/浮层的可读标签与命中区
    /// audit（NFR6.3 自动层；VoiceOver 人工走查在验收门）。样本沿既有
    /// --curator-gallery-audit 铺场注入，侧栏切分区后审瀑布流面与大图浮层面。
    func testDesignGalleryAccessibilityAudit() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--curator-gallery-audit"]
        app.launch()
        let window = app.windows.firstMatch
        XCTAssertTrue(window.waitForExistence(timeout: 15), "主窗口未出现")

        // 样本注入发生在启动 task（150ms 延迟后）；等任意卡片出现即数据就绪
        let anyCard = app.descendants(matching: .any)["gallery-item-card"].firstMatch
        XCTAssertTrue(anyCard.waitForExistence(timeout: 10), "audit 需要真实内容才有意义")

        // 侧栏 Kinds 组切设计图（v6 决议 1：类型是筛选）+ 瀑布视图：瀑布流卡片出现
        let designRow = app.descendants(matching: .any)["gallery-sidebar-kind-designImage"].firstMatch
        XCTAssertTrue(designRow.waitForExistence(timeout: 5), "侧栏设计图类型行未出现")
        designRow.click()
        let masonryButton = app.descendants(matching: .any)["gallery-view-masonry"].firstMatch
        XCTAssertTrue(masonryButton.waitForExistence(timeout: 5), "视图分段未出现")
        masonryButton.click()
        let designCard = app.descendants(matching: .any)["design-image-card"].firstMatch
        XCTAssertTrue(
            designCard.waitForExistence(timeout: 10),
            "瀑布流卡片未出现——设计图分区 audit 需要真实内容"
        )
        try AccessibilityAuditLite.assertNoIssues(in: window)

        // 选区操作条面（AC2.2.2 集成）：右键「为选中项打标签」→ 补选 + 聚焦输入
        designCard.rightClick()
        let tagMenuItem = app.menuItems["为选中项打标签"].firstMatch
        XCTAssertTrue(tagMenuItem.waitForExistence(timeout: 5), "右键打标签入口未出现")
        tagMenuItem.click()
        let selectionBar = window.descendants(matching: .any)["design-selection-bar"].firstMatch
        XCTAssertTrue(selectionBar.waitForExistence(timeout: 5), "选区操作条未出现")
        try AccessibilityAuditLite.assertNoIssues(in: window)

        // 打标签执行链（真实 C1）：输入 → 回车提交 → 批次完成
        let tagField = window.textFields["新标签，逗号分隔"].firstMatch
        XCTAssertTrue(tagField.waitForExistence(timeout: 5), "标签输入框未出现")
        tagField.click()
        tagField.typeText("audit 标签\n")
        // 批次串行本地写在主线程上快速完成；操作条保持（选区保持供检查）
        XCTAssertTrue(selectionBar.waitForExistence(timeout: 5), "批次完成后选区操作条应保持")
        try AccessibilityAuditLite.assertNoIssues(in: window)

        // 大图浮层面：普通点按卡片开浮层（多选是 ⌘ 点按，浏览路径不受影响）
        designCard.click()
        let overlay = app.descendants(matching: .any)["design-large-overlay"].firstMatch
        XCTAssertTrue(overlay.waitForExistence(timeout: 10), "大图浮层未出现")
        try AccessibilityAuditLite.assertNoIssues(in: window)
    }
}

// MARK: - macOS 自动 audit 的轻量实现

/// 走查规则（可自动化的一半）：
/// 1. 可操作控件（button/textField/picker/toggle/searchField）必须有非空可读标签；
/// 2. 可操作控件命中区非零（零尺寸控件 VoiceOver 无法聚焦、鼠标无法命中）；
/// 3. 文本输入必须有 placeholder 或标签（否则 VoiceOver 读不出「这是干嘛的」）。
enum AccessibilityAuditLite {
    struct Issue: CustomStringConvertible {
        let description: String
    }

    static func collectIssues(in element: XCUIElement) -> [Issue] {
        var issues: [Issue] = []

        let interactives: [(XCUIElement.ElementType, String)] = [
            (.button, "button"), (.textField, "textField"), (.picker, "picker"),
            (.toggle, "toggle"), (.searchField, "searchField"),
        ]
        for (type, typeName) in interactives {
            for control in element.descendants(matching: type).allElementsBoundByIndex {
                // _XCUI: 前缀是系统窗口部件（交通灯/缩放），标签由 AppKit 本地化提供，
                // XCUI 查询侧读不到是已知形态——不属于本应用的可修问题。
                if control.identifier.hasPrefix("_XCUI:") {
                    continue
                }
                // AppKit 滚动条部件会以「无标签窄条按钮」形态漏进 button 查询
                // （宽 ≤8pt 的轨道/拇指,折叠态高度还是 0）——系统 chrome,
                // 不是本应用控件,与 _XCUI: 前缀同一豁免口径。
                if control.label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                   control.frame.width > 0, control.frame.width <= 8
                {
                    continue
                }
                let label = control.label.trimmingCharacters(in: .whitespacesAndNewlines)
                if label.isEmpty {
                    issues.append(Issue(description: "\(typeName)(identifier=\(control.identifier)) 没有可读标签"))
                }
                if control.frame.width <= 0 || control.frame.height <= 0 {
                    issues.append(Issue(description: "\(typeName)\(label) 命中区为零"))
                }
            }
        }
        return issues
    }

    static func assertNoIssues(
        in element: XCUIElement,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let issues = collectIssues(in: element)
        guard !issues.isEmpty else { return }
        let report = issues.map { "· \($0.description)" }.joined(separator: "\n")
        XCTFail("可访问性 audit 发现 \(issues.count) 处问题:\n\(report)", file: file, line: line)
    }
}
