@testable import Curator
import XCTest

// MARK: - 设置页配对区状态面（u7 Step 14，fd W1 第 1 步）

/// 为什么测模型而非视图：SwiftUI 视图层零测试是仓内已知缺口，配对区的全部
/// 可错行为（展示/复制/重置）都收在 ExtensionPairingModel 这个薄状态面里——
/// 钉住它等于钉住配对区契约，视图保持纯渲染无需爬视图树。
/// 隔离惯例沿 CaptureServerTests：PairTokenStore/ChannelDirectoryStore 一律
/// 注入临时目录，唯一非磁盘副作用是 NSPasteboard（复制用例的断言对象本体）。
@MainActor final class ExtensionPairingTests: XCTestCase {
    private var baseDir: URL!
    private var directoryStore: ChannelDirectoryStore!
    private var pairStore: PairTokenStore!
    private var submitter: ScriptedSubmitter!
    private var server: CaptureServer!
    private var model: ExtensionPairingModel!
    private var session: URLSession!

    override func setUp() {
        super.setUp()
        baseDir = FileManager.default.temporaryDirectory
            .appending(path: "curator-u7-pairing-\(UUID().uuidString)")
        directoryStore = ChannelDirectoryStore(baseURL: baseDir)
        pairStore = PairTokenStore(baseURL: baseDir)
        submitter = ScriptedSubmitter(root: baseDir.appending(path: "wiki"))
        server = CaptureServer(
            submitter: submitter, directoryStore: directoryStore, pairTokenStore: pairStore
        )
        model = ExtensionPairingModel(server: server, pairStore: pairStore)
        session = URLSession(configuration: .ephemeral)
    }

    override func tearDown() {
        server.stop()
        try? FileManager.default.removeItem(at: baseDir)
        super.tearDown()
    }

    /// 真实起一轮通道（回环随机端口），拿运行目录做展示断言的基线。
    private func startRunningServer() throws -> ChannelDirectory {
        let result = server.start()
        guard case let .running(directory) = result else {
            XCTFail("正常路径必须 running，实际 \(result)")
            throw CancellationError()
        }
        return directory
    }

    // MARK: 展示

    /// 运行态快照：host:port 与配对码就位，复制串是三段单串 `host:port:token`
    /// ——这个形状同时是扩展 Options 页 parsePairingString 的粘贴契约。
    func testSnapshotShowsHostPortAndPairingStringWhenRunning() throws {
        let directory = try startRunningServer()

        let snapshot = model.snapshot

        XCTAssertEqual(snapshot.hostPort, "127.0.0.1:\(directory.port)")
        XCTAssertEqual(snapshot.code, pairStore.read(), "配对码现读 pair.json（与比对基同源）")
        XCTAssertEqual(snapshot.pairingString, "127.0.0.1:\(directory.port):\(snapshot.code)")
        // 粘贴契约钉桩：三段、端口可解析——与 extension/core/pairing 的解析形状对齐
        let segments = snapshot.pairingString.components(separatedBy: ":")
        XCTAssertEqual(segments.count, 3, "单串恰好三段（host:port:token）")
        XCTAssertEqual(Int(segments[1]), directory.port)
    }

    /// 通道未运行（degraded/未 start）：hostPort 与复制串为空——配对不可用
    /// 是旁路状态不报错，但绝不能给出一个打不通的「服务地址」（NFR5.2）。
    func testSnapshotBeforeStartShowsUnavailableWithoutHostPort() {
        let snapshot = model.snapshot

        XCTAssertNil(snapshot.hostPort, "未运行不得展示服务地址")
        XCTAssertEqual(snapshot.pairingString, "", "未运行时复制串必须为空（复制是无效操作）")
        XCTAssertFalse(snapshot.code.isEmpty, "配对码仍应就绪：首次展示即生成（fd W1）")
    }

    // MARK: 复制

    /// 一键复制 = 配对串离开主应用的唯一出口：剪贴板内容必须是完整单串。
    /// 为什么允许碰 NSPasteboard.general：它就是被测行为本体，读回即断言，
    /// 不碰任何磁盘/用户数据。
    func testCopyPlacesSinglePairingStringOnPasteboard() throws {
        _ = try startRunningServer()

        model.copyPairingString()

        let copied = NSPasteboard.general.string(forType: .string)
        XCTAssertEqual(copied, model.snapshot.pairingString, "剪贴板内容 = host:port:token 单串")
    }

    /// 未运行时复制是无效操作：静默不动剪贴板（不写入空串污染剪贴板）。
    func testCopyBeforeStartLeavesPasteboardUntouched() {
        NSPasteboard.general.clearContents()

        model.copyPairingString()

        XCTAssertTrue(
            NSPasteboard.general.types?.isEmpty ?? true,
            "未运行时不得写入剪贴板"
        )
    }

    // MARK: 重置

    /// 重置后快照立即可观察地换码（revision 机制），且新旧不撞。
    func testResetRotatesCodeAndRefreshesSnapshot() throws {
        _ = try startRunningServer()
        let before = model.snapshot.code

        model.resetPairing()

        let after = model.snapshot.code
        XCTAssertNotEqual(after, before, "重置必须轮换出全新配对码")
        XCTAssertEqual(after, pairStore.read(), "展示值与比对基同源（写失败时以仍生效的旧值收回）")
    }

    /// 重置的 wire 面语义（fd W1）：旧配对码对真服务器即刻 401、新码即刻 200
    /// ——配对区的「重置」按钮必须真的等于踢掉已配对扩展。
    func testResetInvalidatesOldTokenAgainstLiveServer() async throws {
        let directory = try startRunningServer()
        let baseURL = try XCTUnwrap(URL(string: "http://127.0.0.1:\(directory.port)"))
        func health(_ token: String) async throws -> Int {
            var request = URLRequest(url: baseURL.appending(path: "health"))
            request.setValue(token, forHTTPHeaderField: "X-Curator-Token")
            let (_, response) = try await session.data(for: request)
            return (response as? HTTPURLResponse)?.statusCode ?? -1
        }

        let oldToken = model.snapshot.code
        model.resetPairing()
        let newToken = model.snapshot.code

        let oldStatus = try await health(oldToken)
        XCTAssertEqual(oldStatus, 401, "旧配对码必须即刻失效（已配对扩展被踢出）")
        let newStatus = try await health(newToken)
        XCTAssertEqual(newStatus, 200, "新配对码必须即刻可用（重新配对通道畅通）")
    }
}
