import Foundation

// MARK: - 来源快照的镜像副本（App Support/Curator/sources/*.json → 库根 _sources/）

//
// 2026-12-07 用户：「可以, 来源快照我也想保存」（B 站 / Dia / GitHub 保存下来的列表也推到 GitHub）。
// 快照正本在 App Support 下、不在资料库里（见 SourceSnapshot.swift 头注）；git 只能推工作区里的文件，
// 所以每轮同步前把快照文件原样复制一份到库根的 _sources/。它只是供推送的副本：App 读的仍是 App Support 那一份。
// JSON 不是 .md，库扫描与指纹都不会碰它（两处都只认 .md）。
// 内容相同的文件不重写——来源每同步一次都会重写整份快照，内容没变就不该算成改动。

nonisolated enum SourceSnapshotMirror {
    static let directoryName = "_sources"

    /// 把 sourceDirectory 里的快照（*.json）复制到 <root>/_sources/，正本里已经没有的就删掉副本。
    /// 返回这次有没有改动。sourceDirectory 没有 / 读不出来 = 什么都不做
    static func sync(from sourceDirectory: URL?, to root: URL) throws -> Bool {
        let fileManager = FileManager.default
        let sources = (sourceDirectory.flatMap {
            try? fileManager.contentsOfDirectory(at: $0, includingPropertiesForKeys: nil)
        } ?? []).filter { $0.pathExtension.lowercased() == "json" }
        let destination = root.appending(path: directoryName, directoryHint: .isDirectory)
        let copies = ((try? fileManager.contentsOfDirectory(at: destination, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension.lowercased() == "json" }
        guard !sources.isEmpty || !copies.isEmpty else { return false }

        var changed = false
        var kept: Set<String> = []
        for source in sources {
            let data = try Data(contentsOf: source)
            kept.insert(source.lastPathComponent)
            let target = destination.appending(path: source.lastPathComponent)
            if (try? Data(contentsOf: target)) == data {
                continue
            }
            try fileManager.createDirectory(at: destination, withIntermediateDirectories: true)
            try data.write(to: target, options: .atomic)
            changed = true
        }
        for stale in copies where !kept.contains(stale.lastPathComponent) {
            try fileManager.removeItem(at: stale)
            changed = true
        }
        return changed
    }
}
