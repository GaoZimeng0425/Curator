@testable import Curator
import XCTest

// MARK: - 通道目录生命周期（W3 / T7③：0600/读回/删除/轮换，基路径注入）

final class ChannelDirectoryTests: XCTestCase {
    private var base: URL!
    private var store: ChannelDirectoryStore!

    override func setUp() {
        super.setUp()
        // NFR5.2 口径：基路径注入临时目录——不依赖 test host 的 App Group entitlements
        base = FileManager.default.temporaryDirectory
            .appending(path: "curator-u3-dir-\(UUID().uuidString)")
        store = ChannelDirectoryStore(baseURL: base)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: base)
        super.tearDown()
    }

    private func permissionsOfChannelFile() throws -> Int {
        let attributes = try FileManager.default.attributesOfItem(
            atPath: store.fileURL.path
        )
        return try XCTUnwrap(attributes[.posixPermissions] as? Int)
    }

    /// NFR7.9：目录文件 0600——token 虽非进程级安全边界，文件面仍只许属主读写。
    func testWriteCreatesOwnerOnlyFile() throws {
        try store.write(ChannelDirectory(port: 51234, token: "tok-a", pid: 4242))

        XCTAssertEqual(try permissionsOfChannelFile(), 0o600)
    }

    /// 读侧现读：写后字段逐项一致（port/token/pid——扩展进程唯一共享事实）。
    func testReadReturnsWrittenFields() throws {
        let directory = ChannelDirectory(port: 51234, token: "tok-b", pid: 4242)
        try store.write(directory)

        XCTAssertEqual(store.read(), directory)
    }

    /// W3/BR3.8：目录缺失 → read() nil（stale 判定起点，扩展侧呈现 appNotRunning）。
    func testReadMissingBaseReturnsNil() {
        XCTAssertNil(store.read())
    }

    /// BR3.4：stop 删除目录文件——退出后 stale 目录不得被复用。
    func testDeleteRemovesChannelFile() throws {
        try store.write(ChannelDirectory(port: 1, token: "tok-c", pid: 1))
        try XCTAssertEqual(FileManager.default.contentsOfDirectory(
            at: base, includingPropertiesForKeys: nil
        ).count, 1)

        store.delete()

        XCTAssertNil(store.read())
        XCTAssertEqual(
            try FileManager.default.contentsOfDirectory(
                at: base, includingPropertiesForKeys: nil
            ).count,
            0
        )
    }

    /// 轮换语义（BR3.4 token 启动期重新生成）：第二次写入完全替换第一次，
    /// 旧 token 不粘文件；重写后权限位仍归 0600（原子写重建文件不允许提权）。
    func testRewriteReplacesStaleDirectoryAndKeepsPermissions() throws {
        try store.write(ChannelDirectory(port: 1000, token: "stale-token", pid: 1))
        let fresh = ChannelDirectory(port: 2000, token: "fresh-token", pid: 2)
        try store.write(fresh)

        XCTAssertEqual(store.read(), fresh)
        XCTAssertEqual(try permissionsOfChannelFile(), 0o600, "重写后权限位不漂移")
    }

    /// delete 幂等：文件不存在时静默成功（退出路径不因已删而报错）。
    func testDeleteIsIdempotentWhenFileMissing() {
        store.delete()
        store.delete()
        XCTAssertNil(store.read())
    }
}
