import Foundation

// MARK: - 文件树指纹（stat-only；跳过无变化时全量解析 761 个 md 的 2s 周期）

/// 全量回看 `~/Curator/**/*.md` 的 路径+mtime+size；结果相同即整跳 refresh 的 parse。
nonisolated enum DirectoryFingerprint {
    struct Key: Equatable, Comparable, Sendable {
        var path: String
        var mtime: Date
        var size: Int

        static func < (lhs: Key, rhs: Key) -> Bool {
            lhs.path < rhs.path
        }
    }

    static func capture(root: URL) -> [Key] {
        var keys: [Key] = []
        let options: [URLResourceKey] = [.contentModificationDateKey, .fileSizeKey, .isRegularFileKey]
        guard let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: options,
            options: [.skipsHiddenFiles]
        ) else { return keys }
        for case let url as URL in enumerator {
            guard url.pathExtension == "md",
                  let values = try? url.resourceValues(forKeys: Set(options)),
                  values.isRegularFile == true
            else { continue }
            keys.append(Key(
                path: url.path,
                mtime: values.contentModificationDate ?? .distantPast,
                size: values.fileSize ?? 0
            ))
        }
        return keys.sorted()
    }
}
