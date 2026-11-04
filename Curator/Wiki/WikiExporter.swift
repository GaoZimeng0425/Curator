import Foundation

// MARK: - SwiftData → 文件树 一次性导出（P1）

//
// 全量落 `<root>/_inbox/`（扁平），归位交给外部 agent（MCP move）。
// 不改、不删源库：CuratorLibrary.sqlite 原样保留作冷备。
// 测试注入临时 root/ImageStore，绝不触碰真实用户目录。

@MainActor
enum WikiExporter {
    struct Report {
        var exported = 0
        var skipped = 0
        var imagesCopied = 0
        var imagesMissing = 0
        var failures: [String] = []

        var summary: String {
            var lines = [
                "导出 \(exported) 条 → _inbox/（跳过 \(skipped)）",
                "图片拷贝 \(imagesCopied) 张（缺失 \(imagesMissing)）",
            ]
            if !failures.isEmpty {
                lines.append("失败 \(failures.count) 条:")
                lines.append(contentsOf: failures.prefix(20).map { "  - \($0)" })
            }
            return lines.joined(separator: "\n")
        }
    }

    @discardableResult
    static func run(root: URL, itemStore: ItemStore, imageStore: ImageStore) throws -> Report {
        let fileStore = FileStore(root: root)
        try fileStore.ensureLayout()

        var report = Report()
        let snapshot = itemStore.snapshot()
        for entry in snapshot.entries {
            let mark = snapshot.marks[entry.canonicalKey]
            let id = WikiID.derive(from: entry.canonicalKey)
            do {
                var item = WikiItem(
                    id: id,
                    title: entry.title,
                    url: entry.url,
                    site: entry.sourceSite,
                    type: entry.type,
                    tags: entry.tags,
                    starred: mark?.favorite ?? false,
                    created: entry.capturedAt,
                    source: mapSource(entry.originRaw),
                    description: entry.purpose?.trimmingCharacters(in: .whitespacesAndNewlines)
                        .nonEmpty,
                    combo: entry.comboItems ?? [],
                    note: mark?.note.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
                    body: entry.body ?? ""
                )
                if let ref = entry.imageFileRef {
                    switch imageStore.resolve(ImageFileRef(raw: ref)) {
                    case let .resolved(source):
                        let rel = try fileStore.importImage(from: source, id: id, fileExtension: source.pathExtension)
                        item.image = rel
                        report.imagesCopied += 1
                    case .missing:
                        report.imagesMissing += 1
                    }
                }
                _ = try fileStore.create(item, preferredDirectory: "_inbox")
                report.exported += 1
            } catch {
                report.skipped += 1
                report.failures.append("\(entry.title)(\(entry.canonicalKey)): \(error)")
            }
        }
        return report
    }

    private static func mapSource(_ originRaw: String) -> WikiSource {
        switch originRaw {
        case "report": .migration
        case "extension": .extension
        case "share": .share
        default: .manual
        }
    }
}

private extension String {
    var nonEmpty: String? {
        isEmpty ? nil : self
    }
}
