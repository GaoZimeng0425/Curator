import Foundation

// MARK: - B 站会话（扫码登录 + 带 cookie 的接口传输；纯接口，不用 WebView）

//
// 登录：申请二维码 → 每秒轮询 → 登录成功那次响应下发 cookie，存成凭证（BilibiliCredentialStore）。
// 请求：URLSession + Cookie 头。登录后补网页端设备标识（buvid3 / buvid4 / b_nut）并调一次激活接口，
// 与 BiliSail 的 web_device_context 一致；每次运行第一次请求前补一次，不靠存盘的那一份。
// 本层不发单测网络：能测的解析与拼装都在 BilibiliCredentials.swift。

@MainActor
final class BilibiliSession: BilibiliTransport {
    static let apiBase = URL(string: "https://api.bilibili.com")!
    /// 桌面浏览器的 UA：B 站接口对空 UA / 非浏览器 UA 不友好
    static let userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
    static let requestTimeoutSeconds: Double = 15

    /// 登录凭证；nil = 没登录
    private(set) var credentials: BilibiliCredentials?

    private let store: BilibiliCredentialStore
    /// 接口请求用：不带系统 cookie 存储，Cookie 头自己拼
    private let apiSession: URLSession
    /// 扫码登录用：要接住登录成功那次响应下发的 cookie
    private let loginSession: URLSession
    private var didPrepareDevice = false

    init(store: BilibiliCredentialStore = BilibiliCredentialStore()) {
        self.store = store
        credentials = store.load()
        apiSession = Self.makeSession(acceptsCookies: false)
        loginSession = Self.makeSession(acceptsCookies: true)
    }

    var isLoggedIn: Bool {
        credentials != nil
    }

    func logOut() {
        credentials = nil
        didPrepareDevice = false
        store.clear()
    }

    // MARK: 扫码登录

    func requestQRLogin() async throws -> BilibiliQRLogin.Ticket {
        let (data, _) = try await perform(BilibiliQRLogin.generateURL, session: loginSession)
        return try BilibiliQRLogin.ticket(from: data)
    }

    /// 轮询一次；回「登录成功」时凭证已经存好
    func poll(_ ticket: BilibiliQRLogin.Ticket) async throws -> BilibiliQRLogin.Status {
        let (data, _) = try await perform(BilibiliQRLogin.pollURL(key: ticket.key), session: loginSession)
        let status = try BilibiliQRLogin.status(from: data)
        guard status == .loggedIn else { return status }
        let cookies = loginSession.configuration.httpCookieStorage?.cookies ?? []
        guard let credentials = BilibiliQRLogin.credentials(fromCookies: cookies) else {
            throw BilibiliAPIError.network("登录成功，但接口没有下发登录凭证")
        }
        // 登录会话里的 cookie 只为取这一次凭证，取完清掉
        loginSession.configuration.httpCookieStorage?.removeCookies(since: .distantPast)
        try store.save(credentials)
        self.credentials = credentials
        didPrepareDevice = false
        return status
    }

    // MARK: 传输

    func get(_ path: String, query: [String: String]) async throws -> Data {
        guard var credentials else { throw BilibiliAPIError.notLoggedIn }
        if !didPrepareDevice {
            didPrepareDevice = true
            await prepareDevice()
            credentials = self.credentials ?? credentials
        }
        let (data, _) = try await perform(Self.apiURL(path: path, query: query), cookie: credentials.cookieHeader, session: apiSession)
        return data
    }

    static func apiURL(path: String, query: [String: String]) -> URL {
        var components = URLComponents(url: apiBase.appending(path: path), resolvingAgainstBaseURL: false)!
        components.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        return components.url!
    }

    // MARK: 内部

    /// 补网页端设备标识并激活这次 buvid（BiliSail 登录后同样做）；拿不到不挡请求
    private func prepareDevice() async {
        guard var credentials else { return }
        guard
            let (data, _) = try? await perform(BilibiliDeviceIdentity.spiURL, session: apiSession),
            let buvid = try? BilibiliDeviceIdentity.buvid(from: data)
        else { return }
        credentials.buvid3 = buvid.b3
        credentials.buvid4 = buvid.b4
        credentials.bNut = String(Int(Date().timeIntervalSince1970))
        self.credentials = credentials
        try? store.save(credentials)
        _ = try? await perform(
            BilibiliDeviceIdentity.activateURL,
            cookie: credentials.cookieHeader,
            session: apiSession,
            method: "POST",
            body: BilibiliDeviceIdentity.activateBody()
        )
    }

    private func perform(
        _ url: URL,
        cookie: String? = nil,
        session: URLSession,
        method: String = "GET",
        body: Data? = nil
    ) async throws -> (Data, HTTPURLResponse) {
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = Self.requestTimeoutSeconds
        // 请求头照 BiliSail 的网页端管线：UA、Referer、Origin、Accept
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("https://www.bilibili.com/", forHTTPHeaderField: "Referer")
        request.setValue("https://www.bilibili.com", forHTTPHeaderField: "Origin")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        if let cookie {
            request.setValue(cookie, forHTTPHeaderField: "Cookie")
        }
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw BilibiliAPIError.network("没有拿到 HTTP 响应")
            }
            // 412 = 平台风控直接掐断连接（响应体不是 JSON）：单列出来，界面才不会误报成「没登录」
            if http.statusCode == 412 {
                throw BilibiliAPIError.riskControlled("请求被拦截（HTTP 412）")
            }
            guard (200 ..< 300).contains(http.statusCode) else {
                throw BilibiliAPIError.network("HTTP \(http.statusCode)")
            }
            return (data, http)
        } catch let error as BilibiliAPIError {
            throw error
        } catch {
            throw BilibiliAPIError.network(error.localizedDescription)
        }
    }

    private static func makeSession(acceptsCookies: Bool) -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = acceptsCookies
        configuration.httpCookieAcceptPolicy = acceptsCookies ? .always : .never
        return URLSession(configuration: configuration)
    }
}
