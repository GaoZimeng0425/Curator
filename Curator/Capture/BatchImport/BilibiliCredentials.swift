import Foundation

// MARK: - B 站登录凭证、落盘与登录相关的纯逻辑（不发网络请求，可脱网测）

//
// 2026-11-28 用户：「扫描为什么是一个 webview? 不是有接口吗?」「把所有 bili 的接口都对一遍」。
// 做法与 BiliSail 的 bili_api 包、接口文档（bilibili-API-collect，docs/login/login_action/QR.md）一致：
// 申请二维码 → 轮询扫码状态 → 登录成功那次响应下发 SESSDATA / bili_jct / DedeUserID；
// 登录后补网页端设备标识（buvid3 / buvid4 / b_nut）并调一次激活接口——BiliSail 的 web_device_context 同样如此。
// 这几个接口只认登录 cookie（SESSDATA），不需要额外签名。
// 2026-11-28 用公开接口实测过（不涉及账号）：申请、轮询、finger/spi、激活都正常返回。

/// 登录凭证：请求时拼成 Cookie 头。设备标识是登录后补的，拿不到也不挡请求。
nonisolated struct BilibiliCredentials: Codable, Equatable, Sendable {
    var sessdata: String
    var biliJct: String
    var dedeUserID: String
    /// 网页端设备标识（finger/spi 给 buvid3 / buvid4；b_nut 是取它时的时间戳）
    var buvid3: String?
    var buvid4: String?
    var bNut: String?

    /// Cookie 请求头的值：只带有的字段
    var cookieHeader: String {
        var pairs = ["SESSDATA=\(sessdata)", "bili_jct=\(biliJct)", "DedeUserID=\(dedeUserID)"]
        if let buvid3 {
            pairs.append("buvid3=\(buvid3)")
        }
        if let buvid4 {
            pairs.append("buvid4=\(buvid4)")
        }
        if let bNut {
            pairs.append("b_nut=\(bNut)")
        }
        return pairs.joined(separator: "; ")
    }
}

// MARK: - 凭证落盘（App Support/Curator 下单文件 0600，与远程只读 token 同一个做法）

final nonisolated class BilibiliCredentialStore {
    static let fileName = "bilibili-credentials.json"

    let fileURL: URL

    /// baseURL 传临时目录 = 测试；默认是 Curator 的 App Support 目录
    init(baseURL: URL? = BilibiliCredentialStore.defaultBaseURL()) {
        fileURL = (baseURL ?? URL(fileURLWithPath: "/no-bilibili-credential-store"))
            .appending(path: Self.fileName)
    }

    static func defaultBaseURL() -> URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appending(path: "Curator", directoryHint: .isDirectory)
    }

    func load() -> BilibiliCredentials? {
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        return try? JSONDecoder().decode(BilibiliCredentials.self, from: data)
    }

    /// 原子写 + 0600：凭证只许属主读写（.atomic 按默认权限重建文件，写后显式收回权限位）
    func save(_ credentials: BilibiliCredentials) throws {
        let container = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: container, withIntermediateDirectories: true)
        try JSONEncoder().encode(credentials).write(to: fileURL, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL.path)
    }

    /// 退出登录：文件删掉
    func clear() {
        try? FileManager.default.removeItem(at: fileURL)
    }
}

// MARK: - 扫码登录（申请 / 轮询的地址与回复解析）

nonisolated enum BilibiliQRLogin {
    /// 申请到的二维码：`url` 画成二维码给手机扫，`key` 用来轮询
    struct Ticket: Equatable, Sendable {
        let url: String
        let key: String
    }

    /// 一次轮询的结果
    enum Status: Equatable, Sendable {
        case waiting
        case scanned
        case expired
        case loggedIn
    }

    static let generateURL = URL(string: "https://passport.bilibili.com/x/passport-login/web/qrcode/generate")!

    static func pollURL(key: String) -> URL {
        var components = URLComponents(string: "https://passport.bilibili.com/x/passport-login/web/qrcode/poll")!
        components.queryItems = [URLQueryItem(name: "qrcode_key", value: key)]
        return components.url!
    }

    /// 申请二维码的回复 → 二维码
    static func ticket(from data: Data) throws -> Ticket {
        guard let value = try decode(GenerateData.self, from: data).data else { throw BilibiliAPIError.malformed }
        return Ticket(url: value.url, key: value.qrcodeKey)
    }

    /// 一次轮询的回复 → 状态：0 登录成功 / 86101 未扫码 / 86090 已扫码未确认 / 86038 已失效。
    /// 不认识的码一律当失效——让用户刷新一张，比卡住强。
    static func status(from data: Data) throws -> Status {
        switch try decode(PollData.self, from: data).data?.code {
        case 0: .loggedIn
        case 86101: .waiting
        case 86090: .scanned
        default: .expired
        }
    }

    /// 登录成功那次轮询的响应头会下发 cookie；SESSDATA 与 bili_jct 都有才算凭证齐了
    static func credentials(fromCookies cookies: [HTTPCookie]) -> BilibiliCredentials? {
        func value(_ name: String) -> String? {
            cookies.first { $0.name == name }?.value
        }
        guard let sessdata = value("SESSDATA"), let biliJct = value("bili_jct") else { return nil }
        return BilibiliCredentials(sessdata: sessdata, biliJct: biliJct, dedeUserID: value("DedeUserID") ?? "")
    }

    private struct GenerateData: Decodable {
        let url: String
        let qrcodeKey: String

        private enum CodingKeys: String, CodingKey {
            case url
            case qrcodeKey = "qrcode_key"
        }
    }

    private struct PollData: Decodable {
        let code: Int
    }
}

// MARK: - 网页端设备标识（登录后补 cookie；取法与激活请求照 BiliSail 的 web_device_context）

nonisolated enum BilibiliDeviceIdentity {
    static let spiURL = URL(string: "https://api.bilibili.com/x/frontend/finger/spi")!
    static let activateURL = URL(string: "https://api.bilibili.com/x/internal/gaia-gateway/ExClimbWuzhi")!

    /// 激活请求里 payload 字段的原文（JSON 串）。如实报操作系统，不编造浏览器指纹。
    static let activatePayload = #"{"3064":1,"39c8":"333.1007.fp.risk","3c43":{"adca":"macos"}}"#

    /// 激活请求的正文：`{"payload": "<上面那段 JSON 串>"}`（application/json）
    static func activateBody() -> Data {
        let escaped = activatePayload.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        return Data(#"{"payload":"\#(escaped)"}"#.utf8)
    }

    /// finger/spi 的回复 → (buvid3, buvid4)
    static func buvid(from data: Data) throws -> (b3: String, b4: String) {
        guard let value = try decode(BuvidData.self, from: data).data else { throw BilibiliAPIError.malformed }
        return (value.b3, value.b4)
    }

    /// 激活接口的回复：code = 0 才算成功
    static func isActivated(from data: Data) -> Bool {
        (try? JSONDecoder().decode(BilibiliEnvelope<EmptyData>.self, from: data))?.code == 0
    }

    private struct EmptyData: Decodable {}

    private struct BuvidData: Decodable {
        let b3: String
        let b4: String

        private enum CodingKeys: String, CodingKey {
            case b3 = "b_3"
            case b4 = "b_4"
        }
    }
}

private nonisolated func decode<Value: Decodable>(_ type: Value.Type, from data: Data) throws -> BilibiliEnvelope<Value> {
    let envelope: BilibiliEnvelope<Value>
    do {
        envelope = try JSONDecoder().decode(BilibiliEnvelope<Value>.self, from: data)
    } catch {
        throw BilibiliAPIError.malformed
    }
    if envelope.code != 0 {
        throw BilibiliAPIError.classify(code: envelope.code, message: envelope.message)
    }
    return envelope
}
