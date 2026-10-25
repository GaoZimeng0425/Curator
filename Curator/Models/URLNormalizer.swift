import Foundation

/// URL 规范化:归并层的唯一事实。同一个仓库在两本手册里的写法差异
/// (协议、www、尾部斜杠、.git 后缀、大小写)都归一到同一个 key。
enum URLNormalizer {
    static func key(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        for scheme in ["https://", "http://"] where s.hasPrefix(scheme) {
            s.removeFirst(scheme.count)
            break
        }
        while s.hasPrefix("www.") { s.removeFirst("www.".count) }
        while s.hasSuffix("/") { s.removeLast() }
        if s.hasSuffix(".git") { s.removeLast(".git".count) }
        while s.hasSuffix("/") { s.removeLast() }
        return s.lowercased()
    }
}
