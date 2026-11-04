import Foundation

// MARK: - 扩展配对凭据（u7，NFR7.11）

nonisolated enum PairTokenConstants {
    /// 与 channel.json 同目录（fd W1）：App Group 容器是两进程共见的唯一落点。
    static let fileName = "pair.json"
}

/// pair.json 的落盘形状：为什么包一层 JSON 而非裸 token 文本——
/// 后续加签发时间等字段保持 additive 演进，裸文本任何变更都是破坏性重写。
nonisolated struct PairTokenRecord: Codable, Equatable {
    let token: String
}

/// 配对码存储：SecRandom 生成 / 0600 原子写 / 重置替换 / 现读（SC-1）。
/// 为什么独立于 ChannelDirectoryStore：主 token 每次 start 轮换，
/// pairToken 只随用户「重置配对」轮换——生命周期不同，绝不共用一条写路径。
final nonisolated class PairTokenStore {
    let fileURL: URL

    /// baseURL 传 nil = 容器解析失败的本地无签名环境：write 静默失败、read 返 nil，
    /// 调用方按「配对不可用但服务不受影响」收敛；测试一律注入临时目录（沿 u3 惯例）。
    init(baseURL: URL? = PairTokenStore.defaultBaseURL()) {
        fileURL = (baseURL ?? URL(fileURLWithPath: "/no-app-group-container"))
            .appending(path: PairTokenConstants.fileName)
    }

    static func defaultBaseURL() -> URL? {
        FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: ChannelConstants.appGroupID
        )
    }

    /// 首配对语义（fd W1）：缺失/损坏才生成一次并落盘；已存在原样返回——
    /// 只在用户重置时轮换。落盘失败（容器不可用）仍返回新值：本进程内
    /// 展示与比对同源，跨进程共享缺失属环境降级，不阻断服务。
    @discardableResult
    func loadOrGenerate() -> String {
        if let record = readRecord() {
            return record.token
        }
        let token = CaptureToken.generate()
        try? writeRecord(PairTokenRecord(token: token))
        return token
    }

    /// 重置=重新生成+原子替换（fd W1「轮换」取此语义）：旧值即刻失效——
    /// 比对基只读当前文件。返回值以文件为准：写失败时返回仍生效的旧值，
    /// 杜绝「界面展示新码、旧码仍有效」的错位。
    @discardableResult
    func regenerate() -> String {
        let token = CaptureToken.generate()
        try? writeRecord(PairTokenRecord(token: token))
        return readRecord()?.token ?? token
    }

    /// 现读不缓存：服务端每个请求从这里取比对基——重置/删除在下一请求即反映。
    func read() -> String? {
        readRecord()?.token
    }

    // MARK: 私有（channel.json 同款写法）

    private func readRecord() -> PairTokenRecord? {
        // 解码失败（残缺/异构）与缺失同语义返 nil——重新生成即自愈
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        return try? JSONDecoder().decode(PairTokenRecord.self, from: data)
    }

    /// 原子写 + 0600：与 ChannelDirectoryStore.write 同模式——
    /// .atomic 会按默认权限重建文件，写后必须显式收回权限位（配对码在文件里）。
    private func writeRecord(_ record: PairTokenRecord) throws {
        let container = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(
            at: container, withIntermediateDirectories: true
        )
        let data = try JSONEncoder().encode(record)
        try data.write(to: fileURL, options: .atomic)
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o600], ofItemAtPath: fileURL.path
        )
    }
}
