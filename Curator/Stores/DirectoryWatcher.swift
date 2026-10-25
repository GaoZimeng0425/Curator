import Foundation

/// 监听单个目录的写入事件(日报文件落地)。基于 VFS 边缘触发的 DispatchSource,
/// 回调已在主队列派发,可直接进入 @MainActor 上下文。
final class DirectoryWatcher {
    private var source: DispatchSourceFileSystemObject?

    init(url: URL, onChange: @escaping @Sendable () -> Void) {
        let fd = open(url.path, O_EVTONLY)
        guard fd >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd, eventMask: [.write], queue: .main
        )
        source.setEventHandler(handler: onChange)
        source.setCancelHandler { close(fd) }
        source.resume()
        self.source = source
    }

    deinit {
        source?.cancel()
    }
}
