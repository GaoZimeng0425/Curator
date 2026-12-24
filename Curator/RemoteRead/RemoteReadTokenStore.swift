import Foundation
import RemoteLinkHost

// MARK: - token 持久化（0600 落盘）

/// App Support 下单文件 0600（FR1.4）。生成与吊销由 remote-link 的 HostLink 做，这里只管存。
/// 不用它自带的 FileTokenStore：文件格式不同，换了的话配对过的手机都要重新扫码
final nonisolated class RemoteReadTokenStore: TokenStore {
    static let fileName = "remote-read-token.json"

    let fileURL: URL

    /// baseURL 传 nil = 生产容器解析失败路径：currentToken 返 nil、save 抛错，
    /// 设置页写明原因——测试一律注入临时目录（与 ChannelDirectoryStore 同法）。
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

    func load() -> String? {
        currentToken()
    }

    private struct TokenRecord: Codable {
        let v: Int
        let token: String
    }

    /// 原子写 + 0600：token 在文件里，权限面只许属主读写（NFR1；
    /// .atomic 按默认权限重建文件，写后必须显式收回权限位——与 ChannelDirectoryStore 同法）。
    func save(_ token: String) throws {
        let container = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: container, withIntermediateDirectories: true)
        try JSONEncoder().encode(TokenRecord(v: 1, token: token)).write(to: fileURL, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL.path)
    }
}
