import Carbon.HIToolbox
@testable import Curator
import XCTest

// MARK: - Carbon 全局热键（W4 / NFR2.1）

/// 热键偏好读写与「热键→面板 Model 就绪」300ms 口径（NFR2.1 的可测半段：
/// 视图首帧是人验半段，双层口径见 performance-design）。
@MainActor final class HotkeyCenterTests: XCTestCase {
    private var suiteName: String!

    override func setUp() async throws {
        try await super.setUp()
        suiteName = "HotkeyCenterTests-\(UUID().uuidString)"
    }

    override func tearDown() async throws {
        if let suiteName {
            UserDefaults().removePersistentDomain(forName: suiteName)
        }
        try await super.tearDown()
    }

    private func freshDefaults() throws -> UserDefaults {
        try XCTUnwrap(UserDefaults(suiteName: suiteName))
    }

    /// 默认热键 = ⌘⇧C（DESIGN.md v5）：键码 C、Carbon 修饰掩码 cmd|shift。
    func testDefaultPreferenceIsCommandShiftC() throws {
        let preference = try HotkeyPreference.load(from: freshDefaults())
        XCTAssertEqual(preference.keyCode, UInt32(kVK_ANSI_C))
        XCTAssertEqual(preference.carbonModifiers, UInt32(cmdKey | shiftKey))
        XCTAssertEqual(preference.displayTitle, "⌘⇧C")
    }

    /// 设置可改：偏好经 UserDefaults 往返；坏值（键码/修饰键为 0）回默认。
    func testPreferenceRoundTripsAndBadValuesFallBack() throws {
        let defaults = try freshDefaults()
        let custom = HotkeyPreference.presets[1] // ⌘⇧V
        custom.save(to: defaults)

        let loaded = HotkeyPreference.load(from: defaults)
        XCTAssertEqual(loaded, custom)

        defaults.set(0, forKey: "\(GlobalHotkeyCenter.storageKey).keyCode")
        XCTAssertEqual(
            HotkeyPreference.load(from: defaults),
            HotkeyPreference.default,
            "键码 0 是坏值，回默认而不是注册一个不存在的热键"
        )
    }

    /// 热键回调链同步完成 < 300ms：activate + 唤起动作在同一 runloop 落定，
    /// 预算只剩 SwiftUI 首帧——NFR2.1 的可测半段（视图首帧是人验半段）。
    func testHotkeyCallbackRunsSynchronouslyUnder300ms() {
        var fired = false
        let center = GlobalHotkeyCenter(onTrigger: { fired = true })

        let start = CFAbsoluteTimeGetCurrent()
        center.handleHotkeyFired()
        let elapsed = CFAbsoluteTimeGetCurrent() - start

        XCTAssertTrue(fired, "热键回调必须同步执行")
        XCTAssertLessThan(elapsed, 0.3, "NFR2.1: 回调应在 300ms 内落定，实测 \(elapsed * 1000)ms")
    }

    /// 注册与换键重注册：start 注册默认键，updatePreference 换 ⌘⇧V 并持久化。
    func testStartAndPreferenceUpdateReregister() throws {
        let defaults = try freshDefaults()
        let center = GlobalHotkeyCenter(
            preference: HotkeyPreference.default,
            onTrigger: {}
        )
        center.start()

        let updated = HotkeyPreference.presets[1]
        let result = center.updatePreference(updated, defaults: defaults)
        XCTAssertTrue(result, "换键重注册应成功（同进程无冲突注册）")
        XCTAssertEqual(center.preference, updated)
        XCTAssertEqual(HotkeyPreference.load(from: defaults), updated, "设置可改已持久化")
        center.stop()
    }
}
