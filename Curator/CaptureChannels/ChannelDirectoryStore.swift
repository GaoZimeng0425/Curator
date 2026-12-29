import Foundation

// MARK: - 通道常量（两进程共源的唯一事实）

/// channel.json 的命名与 App Group id：主应用（写侧）与 ShareExtension（读侧）
/// 共享同一份声明——id 与两 target entitlements 的声明严格一致（T5 前提），
/// 拆两份定义必然漂移，stale 目录判定全靠这份形状。
nonisolated enum ChannelConstants {
    static let appGroupID = "group.dev.curator.channels"
    static let fileName = "channel.json"
    /// 固定回环端口（零配对通道，2026-11-20）：服务端默认绑这里，浏览器扩展
    /// 的 CURATOR_PORT（extension/core/captureClient.ts）同值对齐——扩展不再需要
    /// 任何配置即可找到服务端。选段 1024-49151 的 IANA 稀疏区，避开常见开发端口
    /// 与 macOS 临时端口段（49152-65535）；被占走既有 3 次重试 → degraded 兜底。
    static let fixedPort: UInt16 = 43180
}

// MARK: - 通道目录值对象（entities.md ChannelDirectory）

/// {port, token, pid}——pid 只是扩展判主应用存活的辅助信号；
/// 判定失败的唯一依据是提交结果本身（连接拒绝自然暴露 stale 目录，BR3.8）。
nonisolated struct ChannelDirectory: Codable, Equatable {
    let port: Int
    let token: String
    let pid: Int
}

// MARK: - 目录存储（C-2：写侧生命周期 + 读侧现读）

/// 为什么 nonisolated：写侧挂在 CaptureServer 启停（Network 回调线程），
/// 读侧在扩展进程任意上下文——单文件 IO 不需要 actor 隔离。
final nonisolated class ChannelDirectoryStore {
    let fileURL: URL

    /// baseURL 传 nil = 容器解析失败的生产路径：write 抛错、read 返 nil，
    /// 调用方（CaptureServer.start）按 degraded 收敛（NFR5.2）——
    /// 测试一律注入临时目录，不依赖 test host 的 entitlements（T7③）。
    init(baseURL: URL? = ChannelDirectoryStore.defaultBaseURL()) {
        fileURL = (baseURL ?? URL(fileURLWithPath: "/no-app-group-container"))
            .appending(path: ChannelConstants.fileName)
    }

    static func defaultBaseURL() -> URL? {
        FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: ChannelConstants.appGroupID
        )
    }

    /// 应用自有目录（~/Library/Application Support/Curator）：主应用与 `Curator --mcp`
    /// 都是非沙盒的同一可执行，直接读写这里即可。
    /// 为什么不只用 App Group：自签证书下系统不认组授权，主应用写组容器被拒
    /// （2026-11-15 进程内探测 writeToFile 返回 NO；换成苹果开发证书后没有重测），通道因此整体降级——
    /// 端点文件必须落在应用一定能写的地方，组容器只作分享扩展的尽力镜像。
    static func localBaseURL() -> URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appending(path: "Curator", directoryHint: .isDirectory)
    }

    // MARK: 写侧（start 原子写 / stop 删除）

    /// 原子写 + 0600：token 在文件里，权限面只许属主读写（NFR7.9）；
    /// .atomic 会按默认权限重建文件，所以写后必须显式收回权限位。
    func write(_ directory: ChannelDirectory) throws {
        let container = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(
            at: container, withIntermediateDirectories: true
        )
        let data = try JSONEncoder().encode(directory)
        try data.write(to: fileURL, options: .atomic)
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o600], ofItemAtPath: fileURL.path
        )
    }

    /// 退出即失效（BR3.4）：stop 删除目录文件——幂等，路径不因已删而报错。
    func delete() {
        try? FileManager.default.removeItem(at: fileURL)
    }

    // MARK: 读侧（扩展每次唤起现读，不缓存）

    /// 解码失败（残缺/异构文件）与缺失同语义返 nil——
    /// 扩展侧把两者都归 appNotRunning，靠提交结果而非文件内容判定通道死活。
    func read() -> ChannelDirectory? {
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        return try? JSONDecoder().decode(ChannelDirectory.self, from: data)
    }
}
