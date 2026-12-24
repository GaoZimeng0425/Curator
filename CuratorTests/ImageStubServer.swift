import AppKit
import Foundation
import Network

/// 图片测试用的回环小服务器：每个路径按次序给回应，最后一个一直用下去。真请求、真缓存、真失败，但不出本机
final nonisolated class ImageStubServer: @unchecked Sendable {
    enum Reply {
        case picture(width: Int, height: Int)
        case status(Int)
        case text(String)
        /// 收下请求先不回，等 release() 再给图
        case held(width: Int, height: Int)
    }

    /// 形如 http://127.0.0.1:端口
    let address: String

    private let listener: NWListener
    private let queue = DispatchQueue(label: "image-stub-server")
    private let replies: [String: [Reply]]
    private var requests: [String] = []
    private var waiting: [Waiting] = []

    init(_ replies: [String: [Reply]]) throws {
        self.replies = replies
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        listener = try NWListener(using: parameters)
        let ready = DispatchSemaphore(value: 0)
        listener.stateUpdateHandler = { state in
            if case .ready = state {
                ready.signal()
            }
        }
        // 先占个位，连接来的时候 self 已经初始化完
        let box = Box()
        listener.newConnectionHandler = { box.server?.accept($0) }
        listener.start(queue: queue)
        guard ready.wait(timeout: .now() + 5) == .success, let port = listener.port else {
            throw URLError(.cannotConnectToHost)
        }
        address = "http://127.0.0.1:\(port.rawValue)"
        box.server = self
    }

    private struct Waiting {
        let connection: NWConnection
        let width: Int
        let height: Int
    }

    private final class Box: @unchecked Sendable {
        weak var server: ImageStubServer?
    }

    func url(_ path: String) -> URL {
        URL(string: address + path)!
    }

    func requestCount(_ path: String) -> Int {
        queue.sync { requests.count { $0 == path } }
    }

    /// 压着的请求现在都给图
    func release() {
        queue.sync {
            for entry in waiting {
                send(status: 200, type: "image/png", body: Self.png(width: entry.width, height: entry.height), to: entry.connection)
            }
            waiting = []
        }
    }

    func stop() {
        listener.cancel()
        queue.sync {
            waiting.forEach { $0.connection.cancel() }
            waiting = []
        }
    }

    private func accept(_ connection: NWConnection) {
        connection.start(queue: queue)
        // 图片请求没有正文，头部一次收得下
        connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [weak self] data, _, _, _ in
            guard
                let self, let data,
                let path = String(bytes: data, encoding: .utf8)?.split(separator: " ").dropFirst().first.map(String.init)
            else { return connection.cancel() }
            answer(path, on: connection)
        }
    }

    private func answer(_ path: String, on connection: NWConnection) {
        let earlier = requests.count { $0 == path }
        requests.append(path)
        let script = replies[path] ?? [.status(404)]
        switch script[min(earlier, script.count - 1)] {
        case let .picture(width, height):
            send(status: 200, type: "image/png", body: Self.png(width: width, height: height), to: connection)
        case let .status(code):
            send(status: code, type: "text/plain", body: Data(), to: connection)
        case let .text(text):
            send(status: 200, type: "text/html", body: Data(text.utf8), to: connection)
        case let .held(width, height):
            waiting.append(Waiting(connection: connection, width: width, height: height))
        }
    }

    private func send(status: Int, type: String, body: Data, to connection: NWConnection) {
        let head = "HTTP/1.1 \(status) Stub\r\nContent-Type: \(type)\r\nContent-Length: \(body.count)\r\nConnection: close\r\n\r\n"
        connection.send(content: Data(head.utf8) + body, completion: .contentProcessed { _ in connection.cancel() })
    }

    /// 半透明的单色图
    static func png(width: Int, height: Int) -> Data {
        let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        )!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        NSColor.red.withAlphaComponent(0.5).setFill()
        NSRect(x: 0, y: 0, width: width, height: height).fill()
        NSGraphicsContext.restoreGraphicsState()
        return bitmap.representation(using: .png, properties: [:])!
    }
}
