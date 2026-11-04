import Carbon.HIToolbox
import Foundation
import Observation

// MARK: - 热键偏好（设置可改，W4 / NFR2.1）

/// 全局热键取值：keyCode 是 Mac 虚拟键码（与键盘布局无关），
/// 修饰键用 Carbon 掩码（RegisterEventHotKey 的原生口径）。
/// 存 UserDefaults 的是四个标量，不存对象——迁移与手改都零解析成本。
struct HotkeyPreference: Equatable, Hashable {
    let keyCode: UInt32
    let carbonModifiers: UInt32
    let displayTitle: String

    /// 默认 ⌘⇧C（DESIGN.md v5 快速收录面板）。
    static let `default` = HotkeyPreference(
        keyCode: UInt32(kVK_ANSI_C),
        carbonModifiers: UInt32(cmdKey | shiftKey),
        displayTitle: "⌘⇧C"
    )

    /// 设置面板的预设档：给三档够用的选择，自由改键留待真实需求出现。
    static let presets: [HotkeyPreference] = [
        .default,
        HotkeyPreference(keyCode: UInt32(kVK_ANSI_V), carbonModifiers: UInt32(cmdKey | shiftKey), displayTitle: "⌘⇧V"),
        HotkeyPreference(keyCode: UInt32(kVK_ANSI_C), carbonModifiers: UInt32(optionKey), displayTitle: "⌥C"),
    ]

    static func load(from defaults: UserDefaults = .standard) -> HotkeyPreference {
        let key = GlobalHotkeyCenter.storageKey
        // 哨兵键与 save 写入的标量键保持同一族：没有存过就是默认，存过才逐字段读
        guard defaults.object(forKey: "\(key).keyCode") != nil else { return .default }
        let saved = HotkeyPreference(
            keyCode: UInt32(defaults.integer(forKey: "\(key).keyCode")),
            carbonModifiers: UInt32(defaults.integer(forKey: "\(key).modifiers")),
            displayTitle: defaults.string(forKey: "\(key).title") ?? HotkeyPreference.default.displayTitle
        )
        // 坏值兜底回默认：键码 0 是 A 键（合法值极少这么用），修饰键 0 更不合法
        guard saved.keyCode > 0, saved.carbonModifiers > 0 else { return .default }
        return saved
    }

    func save(to defaults: UserDefaults = .standard) {
        let key = GlobalHotkeyCenter.storageKey
        defaults.set(Int(keyCode), forKey: "\(key).keyCode")
        defaults.set(Int(carbonModifiers), forKey: "\(key).modifiers")
        defaults.set(displayTitle, forKey: "\(key).title")
    }
}

// MARK: - Carbon 全局热键中心

/// RegisterEventHotKey 全局热键：⌘⇧C 唤起收录面板（设置可改，改后重注册）。
/// 热键事件经 HIToolbox 派发进主线程事件循环（NSApplication 主循环天然承接），
/// 从回调到面板 Model 的路径全同步——300ms 预算只花在 SwiftUI 首帧（NFR2.1）。
/// @Observable：Settings 的热键选择器要读当前偏好（环境注入的最小要求）。
@Observable
@MainActor
final class GlobalHotkeyCenter {
    static let storageKey = "curator.capture-hotkey"
    /// 热键签名四字符码：与 id 一起区分「这是我们的热键」
    private static let signature: OSType = 0x4375_7274 // 'Curt'

    private(set) var preference: HotkeyPreference
    let onTrigger: () -> Void
    // nonisolated(unsafe)：deinit（nonisolated）要释放 Carbon 句柄——
    // 纯 C 句柄释放线程安全，运行期读写仍全在 MainActor 上。
    private nonisolated(unsafe) var hotKeyRef: EventHotKeyRef?
    private nonisolated(unsafe) var eventHandlerRef: EventHandlerRef?

    init(
        preference: HotkeyPreference = .load(),
        onTrigger: @escaping () -> Void
    ) {
        self.preference = preference
        self.onTrigger = onTrigger
    }

    deinit {
        // Carbon 句柄的释放不需要 MainActor（纯 C 释放），deinit 拿不到隔离上下文时直接调
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
        }
        if let eventHandlerRef {
            RemoveEventHandler(eventHandlerRef)
        }
    }

    /// 注册（应用就绪后调用一次）：装键盘事件处理器 + 注册热键。
    @discardableResult
    func start() -> Bool {
        guard installHandlerIfNeeded() else { return false }
        return registerHotKey()
    }

    func stop() {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            self.hotKeyRef = nil
        }
    }

    /// 设置可改：换偏好即重注册（旧热键先注销，失败保持旧值）。
    @discardableResult
    func updatePreference(
        _ preference: HotkeyPreference,
        defaults: UserDefaults = .standard
    ) -> Bool {
        stop()
        self.preference = preference
        preference.save(to: defaults)
        let registered = registerHotKey()
        if !registered {
            // 回滚到上一个可用值，绝不让用户困在没有全局热键的状态里
            self.preference = HotkeyPreference.load(from: defaults)
            _ = registerHotKey()
        }
        return registered
    }

    /// 热键命中（300ms 计时断言的入口）：回调链上的同步动作。
    func handleHotkeyFired() {
        onTrigger()
    }

    // MARK: 私有

    private func installHandlerIfNeeded() -> Bool {
        guard eventHandlerRef == nil else { return true }
        // 四字符码常量在 Swift 侧导入为 Int，EventTypeSpec 字段要 UInt32——显式转换
        var eventType = EventTypeSpec(
            eventClass: UInt32(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        // userData 带 Unmanaged 指针进 C 回调；center 由 App 持有（@State），
        // 生命周期与进程一致，unretained 不会悬垂。
        let center = Unmanaged.passUnretained(self).toOpaque()
        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            captureHotKeyEventHandler,
            1,
            &eventType,
            center,
            &eventHandlerRef
        )
        return status == noErr
    }

    private func registerHotKey() -> Bool {
        guard hotKeyRef == nil else { return true }
        let hotKeyID = EventHotKeyID(signature: Self.signature, id: UInt32(1))
        return RegisterEventHotKey(
            preference.keyCode,
            preference.carbonModifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        ) == noErr
    }
}

// MARK: - Carbon C 回调

/// 为什么 nonisolated 顶层函数：app target 默认 MainActor 隔离会把函数变 MainActor，
/// 而 @convention(c) 指针不允许任何隔离。热键事件只在主线程派发，
/// assumeIsolated 是对「主循环承接 HIToolbox」这一既成事实的断言而非赌注。
private nonisolated func captureHotKeyEventHandler(
    _ nextHandler: EventHandlerCallRef?,
    _ event: EventRef?,
    _ userData: UnsafeMutableRawPointer?
) -> OSStatus {
    guard let event, let userData else { return noErr }
    var hotKeyID = EventHotKeyID()
    let status = GetEventParameter(
        event,
        EventParamName(kEventParamDirectObject),
        EventParamType(typeEventHotKeyID),
        nil,
        MemoryLayout<EventHotKeyID>.size,
        nil,
        &hotKeyID
    )
    guard status == noErr, hotKeyID.signature == 0x4375_7274 else {
        return OSStatus(eventNotHandledErr)
    }
    let center = Unmanaged<GlobalHotkeyCenter>.fromOpaque(userData).takeUnretainedValue()
    MainActor.assumeIsolated {
        center.handleHotkeyFired()
    }
    return noErr
}
