import Foundation
import RemoteLinkCore
import RemoteLinkHost

/// remote-link 决定在哪几个地址上听、放谁进来；这里是「怎么听」：每个地址起一个引擎
nonisolated struct RemoteReadListeners: ListenerFactory {
    /// 端口被占时试几次、隔多久：更新 App 时，上一个 Curator 可能还没退干净
    static let attempts = 3
    static let pause = Duration.milliseconds(300)

    let handler: RemoteReadHandler
    let onCapture: RemoteWriteCaptureHandler?
    let onMove: RemoteWriteMoveHandler?

    func listen(on address: NetAddress, port: Int, gate: Gate) async throws -> any LinkListener {
        for _ in 1 ..< Self.attempts {
            if let engine = try? await start(address, port, gate) { return engine }
            try await Task.sleep(for: Self.pause)
        }
        return try await start(address, port, gate)
    }

    private func start(_ address: NetAddress, _ port: Int, _ gate: Gate) async throws -> RemoteReadEngine {
        let engine = try RemoteReadEngine(
            address: address, port: port, gate: gate, handler: handler, onCapture: onCapture, onMove: onMove
        )
        do {
            try await engine.start()
        } catch {
            await engine.stop()
            throw error
        }
        return engine
    }
}
