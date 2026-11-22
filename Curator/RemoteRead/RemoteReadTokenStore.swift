import Foundation
import Security

// MARK: - 远程只读面准入 token（FR1.4/NFR1）

/// 只读面 token 的生成源：每次调用产出全新 256bit 熵（SecRandomCopyBytes），
/// hex 编码与 CaptureServer 主 token 同形——恒定时间比较直接复用 TokenComparison。
nonisolated enum RemoteReadToken {
    static func generate() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        let status = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        // 系统熵源不可用属启动级故障：静默降级弱 token 反而扩大攻击面，宁可停
        // （与 CaptureToken 同口径，NFR1）
        precondition(status == errSecSuccess, "SecRandomCopyBytes 失败: \(status)")
        return bytes.map { String(format: "%02x", $0) }.joined()
    }
}

// MARK: - token 持久化（生成 / 0600 落盘 / 吊销）

/// App Support 下单文件 0600（FR1.4）：再生成即吊销——regenerate 覆写落盘后，
/// 运行中的服务经 refreshToken 换入新值，旧 token 的下一次请求即被 401 拒绝。
final nonisolated class RemoteReadTokenStore {
    static let fileName = "remote-read-token.json"

    let fileURL: URL

    /// baseURL 传 nil = 生产容器解析失败路径：currentToken 返 nil、写入静默不达，
    /// 服务按 degraded 收敛——测试一律注入临时目录（与 ChannelDirectoryStore 同法）。
    init(baseURL: URL? = RemoteReadTokenStore.defaultBaseURL()) {
        fileURL = (baseURL ?? URL(fileURLWithPath: "/no-remote-read-store"))
            .appending(path: Self.fileName)
    }

    static func defaultBaseURL() -> URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appending(path: "Curator", directoryHint: .isDirectory)
    }

    // MARK: 读写

    /// 现读盘上 token；缺失/残缺/异构 = nil（未配置过，与服务未启动同语义）。
    func currentToken() -> String? {
        guard
            let data = try? Data(contentsOf: fileURL),
            let record = try? JSONDecoder().decode(TokenRecord.self, from: data)
        else { return nil }
        return record.token
    }

    /// 读；没有则生成并 0600 落盘（首次开启远程只读的零输入路径，FR1.4）。
    func loadOrCreate() -> String {
        if let existing = currentToken() {
            return existing
        }
        let token = RemoteReadToken.generate()
        persist(token)
        return token
    }

    /// 再生成即吊销（FR1.4）：新 token 覆写落盘，旧值即刻失效。
    @discardableResult
    func regenerate() -> String {
        let token = RemoteReadToken.generate()
        persist(token)
        return token
    }

    private struct TokenRecord: Codable {
        let v: Int
        let token: String
    }

    /// 原子写 + 0600：token 在文件里，权限面只许属主读写（NFR1；
    /// .atomic 按默认权限重建文件，写后必须显式收回权限位——与 ChannelDirectoryStore 同法）。
    private func persist(_ token: String) {
        let container = fileURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: container, withIntermediateDirectories: true)
        guard let data = try? JSONEncoder().encode(TokenRecord(v: 1, token: token)) else { return }
        try? data.write(to: fileURL, options: .atomic)
        try? FileManager.default.setAttributes(
            [.posixPermissions: 0o600], ofItemAtPath: fileURL.path
        )
    }
}
