import Foundation

// MARK: - 搜索词（一个词怎么在一段文字里找）

/// 为什么不用 `text.lowercased().contains(term)`：它先给整段文字造一份小写副本，再逐「字」（Character，
/// 要切字形簇、比规范等价）比对。2026-12-25 实测 1609 条、15 MB 正文搜一个词要 1.1 秒 CPU，
/// 机器忙的时候拖到几十秒，而且都在主线程上。这里直接比 UTF-8 字节，不造副本。
///
/// 结果与旧写法一致，只有一处更宽：词后面紧跟组合符号（如 `e` 后跟单独的重音符）时，旧写法不算命中，这里算。
nonisolated struct SearchTerm: Sendable, ExpressibleByStringLiteral {
    /// 小写后的词，展示用
    let text: String
    /// 可按字节比时的 UTF-8；nil = 这个词得走旧写法（见 isByteComparable）
    private let bytes: [UInt8]?

    init(_ raw: String) {
        text = raw.lowercased()
        bytes = Self.isByteComparable(text) ? Array(text.utf8) : nil
    }

    init(stringLiteral value: String) {
        self.init(value)
    }

    func occurs(in field: String) -> Bool {
        guard let bytes else {
            return field.lowercased().contains(text)
        }
        var field = field
        return field.withUTF8 { haystack in
            bytes.withUnsafeBufferPointer { Self.contains($0, in: haystack) }
        }
    }

    /// 字节比对只折叠 A-Z 的大小写。词里有带大小写的非 ASCII 字母（é、я、全角 ａ），或有多种等价写法的字
    /// （が 可以写成 か 加浊点）时，字节不同也可能是同一个字，仍交给旧写法。中文、英文、数字都不在此列。
    private static func isByteComparable(_ text: String) -> Bool {
        text.unicodeScalars.allSatisfy { scalar in
            scalar.isASCII || !(scalar.properties.isCased || scalar.properties.changesWhenLowercased)
        } && text.unicodeScalars.elementsEqual(text.decomposedStringWithCanonicalMapping.unicodeScalars)
    }

    /// needle 已是小写；haystack 逐字节折叠后比
    private static func contains(_ needle: UnsafeBufferPointer<UInt8>, in haystack: UnsafeBufferPointer<UInt8>) -> Bool {
        guard let first = needle.first else { return true }
        guard haystack.count >= needle.count else { return false }
        for start in 0 ... (haystack.count - needle.count) where lowercasedASCII(haystack[start]) == first {
            var matched = 1
            while matched < needle.count, lowercasedASCII(haystack[start + matched]) == needle[matched] {
                matched += 1
            }
            if matched == needle.count {
                return true
            }
        }
        return false
    }

    private static func lowercasedASCII(_ byte: UInt8) -> UInt8 {
        byte &- 0x41 < 26 ? byte | 0x20 : byte
    }
}
