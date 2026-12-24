@testable import Curator
import XCTest

// MARK: - 连接方式与来源准入的用例（2026-12-19：远程访问可选 Tailscale / 飞连，方案照 remotesync）

// 执行口径：写而不自跑——build.sh 门 A 收口执行。
// 网段表与 Android 端 ConnectionPayloadTest 是同一组用例（那边只认 IPv4），改网段要两边一起改。
// 网卡地址表一律注入，不读测试机的真网卡；引擎用例只绑回环随机端口。

/// 一张像真实 Mac 的网卡表：回环、局域网、链路本地、飞连隧道（私网地址）、Tailscale 隧道（100.x）
private nonisolated enum Fixtures {
    static let table = [
        InterfaceAddress(name: "lo0", address: "127.0.0.1"),
        InterfaceAddress(name: "en0", address: "172.28.96.235"),
        InterfaceAddress(name: "en7", address: "169.254.136.73"),
        InterfaceAddress(name: "utun4", address: "192.168.56.114"),
        InterfaceAddress(name: "utun5", address: "100.101.102.103"),
    ]
}

/// 一张都不放行的网：验「来源不在准入网段 → 读请求之前就 403」
private nonisolated struct RejectAllAdmission: RemoteReadAdmission {
    var rejectionMessage: String { "只接受来自测试网的连接" }

    func admits(_ address: String) -> Bool { false }
}

/// 测试里可变的连接方式：@Sendable 闭包不能捕获可变变量
private final nonisolated class ModeBox: @unchecked Sendable {
    var mode: RemoteReadConnectionMode

    init(_ mode: RemoteReadConnectionMode) {
        self.mode = mode
    }
}

@MainActor
final class RemoteReadNetworkTests: XCTestCase {
    private var baseDir: URL!
    private var library: WikiLibrary!
    private var tokenStore: RemoteReadTokenStore!
    private var servers: [RemoteReadServer] = []

    override func setUp() {
        super.setUp()
        baseDir = FileManager.default.temporaryDirectory
            .appending(path: "curator-remote-network-\(UUID().uuidString)")
        library = WikiLibrary(
            root: baseDir.appending(path: "wiki"),
            proposalStore: PendingProposalStore(fileURL: baseDir.appending(path: "pending.jsonl"))
        )
        tokenStore = RemoteReadTokenStore(baseURL: baseDir.appending(path: "tokens"))
    }

    override func tearDown() {
        servers.forEach { $0.stop() }
        try? FileManager.default.removeItem(at: baseDir)
        super.tearDown()
    }

    // MARK: 准入网段表（两档互斥，回环两种都放行）

    func testTailscaleNetworkAdmitsOnlyTailnetAndLoopback() {
        let network = TailscaleNetwork()
        for admitted in ["100.64.0.0", "100.127.255.255", "100.101.102.103", "fd7a:115c:a1e0::1",
                         "127.0.0.1", "::1", "::ffff:127.0.0.1", "::ffff:100.64.0.1"]
        {
            XCTAssertTrue(network.admits(admitted), "Tailscale 网段与回环放行：\(admitted)")
        }
        for rejected in ["100.128.0.0", "100.63.255.255", "192.168.1.1", "10.0.0.1", "fd7a:115c:a1e1::1",
                         "fe80::1%en0", "8.8.8.8", "example.com", "", "100.64.1"]
        {
            XCTAssertFalse(network.admits(rejected), "其余一律不放行：\(rejected)")
        }
        XCTAssertEqual(network.rejectionMessage, "只接受来自 Tailscale 网络的连接")
    }

    func testFeilianNetworkAdmitsOnlyPrivateAndLoopback() {
        let network = FeilianNetwork()
        for admitted in ["10.0.0.1", "10.255.255.255", "172.16.0.1", "172.31.255.255", "192.168.0.1",
                         "192.168.56.114", "127.0.0.1", "::1", "::ffff:192.168.1.1"]
        {
            XCTAssertTrue(network.admits(admitted), "私网 IPv4 与回环放行：\(admitted)")
        }
        for rejected in ["172.15.255.255", "172.32.0.1", "192.169.0.1", "100.64.0.1", "100.101.102.103",
                         "8.8.8.8", "169.254.1.1", "fd7a:115c:a1e0::1", "example.com", ""]
        {
            XCTAssertFalse(network.admits(rejected), "其余一律不放行（Tailscale 段在飞连方式下照样拒）：\(rejected)")
        }
        XCTAssertEqual(network.rejectionMessage, "只接受来自飞连或局域网的连接")
    }

    func testNetPolicyRangeHelpersExcludeLoopback() {
        XCTAssertTrue(NetPolicy.isTailscaleAddress("100.64.0.1"))
        XCTAssertTrue(NetPolicy.isTailscaleAddress("fd7a:115c:a1e0:abcd::1"))
        XCTAssertFalse(NetPolicy.isTailscaleAddress("127.0.0.1"), "回环不算 Tailscale 网段")
        XCTAssertFalse(NetPolicy.isTailscaleAddress("192.168.1.1"))

        XCTAssertTrue(NetPolicy.isPrivateIPv4("172.20.1.2"))
        XCTAssertTrue(NetPolicy.isPrivateIPv4("::ffff:10.1.2.3"), "IPv4-mapped 按 IPv4 判")
        XCTAssertFalse(NetPolicy.isPrivateIPv4("100.64.0.1"), "CGNAT 段不是私网")
        XCTAssertFalse(NetPolicy.isPrivateIPv4("fd7a:115c:a1e0::1"), "纯 IPv6 永远不是私网")
        XCTAssertFalse(NetPolicy.isPrivateIPv4("127.0.0.1"), "回环不算私网")
    }

    // MARK: 连接方式

    func testConnectionModeResolvesNetworkAndStoredValue() {
        XCTAssertTrue(RemoteReadConnectionMode.tailscale.network is TailscaleNetwork)
        XCTAssertTrue(RemoteReadConnectionMode.feilian.network is FeilianNetwork)
        XCTAssertEqual(RemoteReadConnectionMode.allCases.map(\.title), ["Tailscale", "飞连"], "设置页的分段按这个顺序")

        XCTAssertEqual(RemoteReadConnectionMode.fromStored(nil), .tailscale, "没存过 = Tailscale")
        XCTAssertEqual(RemoteReadConnectionMode.fromStored("feilian"), .feilian)
        XCTAssertEqual(RemoteReadConnectionMode.fromStored("FEILIAN"), .tailscale, "只认小写串")
        XCTAssertEqual(RemoteReadConnectionMode.fromStored("wireguard"), .tailscale, "不认识的都是缺省")
    }

    // MARK: 本机地址（先隧道后局域网；蜂窝不排在 Wi-Fi 前面）

    func testLocalAddressesPickAdvertisedAddress() {
        XCTAssertEqual(LocalAddresses.tailscale(Fixtures.table), "100.101.102.103", "Tailscale 地址在任何网卡上都算")
        XCTAssertEqual(LocalAddresses.tunnelPrivate(Fixtures.table), "192.168.56.114", "隧道上第一个私网地址 = 飞连给的")
        XCTAssertEqual(LocalAddresses.lanPrivate(Fixtures.table, defaultInterface: "en0"), "172.28.96.235")
        XCTAssertEqual(
            LocalAddresses.lanPrivate(Fixtures.table, defaultInterface: "ppp0"),
            "172.28.96.235",
            "默认网卡不在表里：按顺序取第一个普通网卡上的私网地址，链路本地与回环跳过"
        )
        XCTAssertEqual(
            LocalAddresses.advertised(Fixtures.table, defaultInterface: "en0"),
            "192.168.56.114",
            "飞连方式先报隧道地址"
        )

        let lanOnly = [InterfaceAddress(name: "en0", address: "172.28.96.235"), InterfaceAddress(name: "lo0", address: "127.0.0.1")]
        XCTAssertEqual(LocalAddresses.advertised(lanOnly, defaultInterface: "en0"), "172.28.96.235", "没有隧道就退回局域网")
        XCTAssertNil(LocalAddresses.advertised([], defaultInterface: "en0"), "一张都没有是 nil")
        XCTAssertNil(LocalAddresses.tailscale(lanOnly), "局域网地址不是 Tailscale 地址")
    }

    func testLanPrivatePrefersDefaultInterfaceOverCellular() {
        let phone = [InterfaceAddress(name: "rmnet_data0", address: "10.1.2.3"), InterfaceAddress(name: "wlan0", address: "192.168.1.5")]
        XCTAssertEqual(
            LocalAddresses.lanPrivate(phone, defaultInterface: "wlan0"),
            "192.168.1.5",
            "蜂窝网卡的地址也是私网，不能让它排在 Wi-Fi 前面"
        )
        XCTAssertEqual(LocalAddresses.lanPrivate(phone, defaultInterface: nil), "10.1.2.3", "读不到默认网卡时按传入顺序")
    }

    // MARK: 链路（调用方只问它，不按连接方式分叉）

    func testLinksReadOwnAddressFromInjectedInterfaces() {
        let tailscale = RemoteReadConnectionMode.tailscale.link(addresses: { Fixtures.table }, defaultInterface: { "en0" })
        let feilian = RemoteReadConnectionMode.feilian.link(addresses: { Fixtures.table }, defaultInterface: { "en0" })
        XCTAssertEqual(tailscale.ownAddress(), "100.101.102.103")
        XCTAssertEqual(feilian.ownAddress(), "192.168.56.114")
        XCTAssertFalse(tailscale.admissionNote.isEmpty)
        XCTAssertFalse(tailscale.noAddressReason.isEmpty)
        XCTAssertFalse(feilian.admissionNote.isEmpty)
        XCTAssertFalse(feilian.noAddressReason.isEmpty)

        let lanOnly = [InterfaceAddress(name: "en0", address: "172.28.96.235")]
        XCTAssertNil(RemoteReadConnectionMode.tailscale.link(addresses: { lanOnly }).ownAddress(), "Tailscale 没连上：没有地址")
        XCTAssertEqual(
            RemoteReadConnectionMode.feilian.link(addresses: { lanOnly }, defaultInterface: { nil }).ownAddress(),
            "172.28.96.235",
            "飞连没连但上了局域网：报局域网地址"
        )
        XCTAssertNil(RemoteReadConnectionMode.feilian.link(addresses: { [] }).ownAddress())
    }

    // MARK: 服务：地址跟连接方式走，监听不随网络起落

    func testServerAdvertisesAddressOfCurrentNetwork() {
        let box = ModeBox(.feilian)
        let server = makeServer(mode: box, table: Fixtures.table)

        let started = server.start()

        guard case let .running(host, port) = started else { return XCTFail("回环端口不可绑：\(started)") }
        XCTAssertEqual(host, "192.168.56.114", "飞连：报隧道上的私网地址")
        XCTAssertGreaterThan(port, 0)

        box.mode = .tailscale
        server.refreshAddress()
        XCTAssertEqual(server.advertisedHost, "100.101.102.103", "换了连接方式，重算后地址跟着换")
        XCTAssertEqual(server.mode, .tailscale)

        box.mode = .feilian
        server.refreshAddress()
        XCTAssertEqual(server.advertisedHost, "192.168.56.114")
    }

    func testServerKeepsListeningWhenCurrentNetworkHasNoAddress() {
        let lanOnly = [InterfaceAddress(name: "en0", address: "172.28.96.235")]
        let server = makeServer(mode: ModeBox(.tailscale), table: lanOnly)

        let started = server.start()

        guard case let .running(host, port) = started else { return XCTFail("回环端口不可绑：\(started)") }
        XCTAssertNil(host, "没有 Tailscale 地址时报不出地址")
        XCTAssertTrue(server.isRunning, "但监听照样起来：连上以后不用回来重开开关")
        XCTAssertGreaterThan(port, 0)
        XCTAssertTrue(server.link.noAddressReason.contains("飞连"), "原因里指向另一条路")
        XCTAssertNil(server.lastDegradedReason)
    }

    func testStopClearsAddress() {
        let server = makeServer(mode: ModeBox(.feilian), table: Fixtures.table)
        _ = server.start()
        XCTAssertNotNil(server.advertisedHost)

        server.stop()

        XCTAssertNil(server.advertisedHost)
        XCTAssertFalse(server.isRunning)
    }

    // MARK: 引擎：来源准入在读请求之前

    func testEngineAnswers403BeforeReadingRequestWhenSourceIsNotAdmitted() async throws {
        let engine = RemoteReadEngine()
        defer { engine.shutdown() }
        let port = try XCTUnwrap(engine.bind(host: "127.0.0.1", port: 0))
        engine.activate(
            token: "token",
            admission: { RejectAllAdmission() },
            handler: { _, respond in respond(200, "application/json", Data("[]".utf8)) }
        )

        let (data, response) = try await get(port: port, path: "/api/v1/tree", token: "token")

        XCTAssertEqual(response.statusCode, 403)
        XCTAssertTrue(
            String(decoding: data, as: UTF8.self).contains(RejectAllAdmission().rejectionMessage),
            "403 带这种网自己那句"
        )
    }

    func testEngineAdmitsLoopbackUnderBothNetworks() async throws {
        let networks: [any RemoteReadAdmission] = [TailscaleNetwork(), FeilianNetwork()]
        for network in networks {
            let engine = RemoteReadEngine()
            defer { engine.shutdown() }
            let port = try XCTUnwrap(engine.bind(host: "127.0.0.1", port: 0))
            engine.activate(
                token: "token",
                admission: { network },
                handler: { _, respond in respond(200, "application/json", Data("[]".utf8)) }
            )

            let (data, response) = try await get(port: port, path: "/api/v1/tree", token: "token")

            XCTAssertEqual(response.statusCode, 200, "回环两种网都放行：\(type(of: network))")
            XCTAssertEqual(data, Data("[]".utf8))
        }
    }

    // MARK: 搭建助手

    private func makeServer(
        mode: ModeBox,
        table: [InterfaceAddress]
    ) -> RemoteReadServer {
        let server = RemoteReadServer(
            library: library,
            tokenStore: tokenStore,
            bindHost: { "127.0.0.1" },
            portProvider: { 0 },
            connectionMode: { mode.mode },
            addresses: { table },
            defaultInterface: { "en0" }
        )
        servers.append(server)
        return server
    }

    private func get(port: UInt16, path: String, token: String) async throws -> (Data, HTTPURLResponse) {
        var request = try URLRequest(url: XCTUnwrap(URL(string: "http://127.0.0.1:\(port)\(path)")))
        request.setValue(token, forHTTPHeaderField: "X-Curator-Token")
        let (data, response) = try await URLSession.shared.data(for: request)
        return try (data, XCTUnwrap(response as? HTTPURLResponse))
    }
}
