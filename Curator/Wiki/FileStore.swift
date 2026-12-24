import Foundation

// MARK: - 文件树存储（事实来源唯一写盘面）

//
// 布局:<root>/{_inbox,images,_wiki,_sources,<主题>/…}。md 原子写（同卷 tmp+rename,经 Data.atomic）；
// 删除=移入废纸篓（FileManager.trashItem，可逆）。所有相对路径拒绝绝对路径与 `..`。
// nonisolated：纯文件 IO，不绑 actor（与 ImageStore 同构）。

final nonisolated class FileStore {
    let root: URL

    var inboxURL: URL {
        root.appending(path: "_inbox", directoryHint: .isDirectory)
    }

    var imagesURL: URL {
        root.appending(path: "images", directoryHint: .isDirectory)
    }

    /// Wiki 页的文件夹（_wiki/）：agent 写的综述，不是条目、也不是分类目录
    var wikiURL: URL {
        root.appending(path: WikiPageCodec.directoryName, directoryHint: .isDirectory)
    }

    /// 来源目录（B 站 / Dia / GitHub）「同步」保存的列表：每个来源一份 json。不是条目，也不是分类目录
    static let sourcesDirectoryName = "_sources"

    var sourcesURL: URL {
        root.appending(path: Self.sourcesDirectoryName, directoryHint: .isDirectory)
    }

    /// 不放条目的约定目录：扫描整个跳过，条目也不能挪进去
    private static let reservedDirectories: Set<String> = [WikiPageCodec.directoryName, sourcesDirectoryName]

    init(root: URL) {
        self.root = root
    }

    // MARK: 目录约定

    func ensureLayout() throws {
        try FileManager.default.createDirectory(at: inboxURL, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: imagesURL, withIntermediateDirectories: true)
    }

    // MARK: 扫描

    struct ScanResult {
        var items: [WikiItem]
        /// 没进列表的文件：相对路径+原因（解析失败、与另一份编号重复；计数呈现，不静默吞掉）。
        var failures: [(path: String, reason: String)]
    }

    /// 全量扫描 `.md`；隐藏文件跳过；失败条目跳过并计入 failures。
    func scan() -> ScanResult {
        var result = ScanResult(items: [], failures: [])
        let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        )
        guard let enumerator else { return result }
        for case let fileURL as URL in enumerator {
            let rel = relativePath(of: fileURL)
            // _wiki/ 里是 Wiki 页、_sources/ 里是来源列表，都不是条目：整个文件夹跳过（页由 scanPages 读）
            if Self.reservedDirectories.contains(rel) {
                enumerator.skipDescendants()
                continue
            }
            guard fileURL.pathExtension.lowercased() == "md", !Self.isReserved(rel) else { continue }
            do {
                let text = try String(contentsOf: fileURL, encoding: .utf8)
                let item = try FrontmatterCodec.decode(text, path: rel)
                result.items.append(item)
            } catch {
                result.failures.append((rel, String(describing: error)))
            }
        }
        result.items.sort { ($0.created, $0.id) > ($1.created, $1.id) }
        return Self.keepingOnePerID(result)
    }

    /// 一个编号（= 一个链接）只认一条：已归位的优先于「待整理」里的，都一样就认收录时间晚的。
    /// 多出来的文件不动，如实记进 failures。两份都进列表的话，选中、归位、删除按编号找到的总是同一份，
    /// 会动错文件（两台 Mac 各自收了同一个链接再同步到一起，就会有两份）
    private static func keepingOnePerID(_ scanned: ScanResult) -> ScanResult {
        var chosen: [String: WikiItem] = [:]
        for item in scanned.items {
            guard let current = chosen[item.id] else {
                chosen[item.id] = item
                continue
            }
            if isInInbox(current), !isInInbox(item) {
                chosen[item.id] = item
            }
        }
        guard chosen.count < scanned.items.count else { return scanned }
        let extras = scanned.items.compactMap { item -> (path: String, reason: String)? in
            guard let kept = chosen[item.id], kept.path != item.path else { return nil }
            return (item.path, "和「\(kept.path)」是同一个链接，只列出那一份")
        }
        return ScanResult(
            items: scanned.items.filter { chosen[$0.id]?.path == $0.path },
            failures: scanned.failures + extras
        )
    }

    private static func isInInbox(_ item: WikiItem) -> Bool {
        item.path.hasPrefix("_inbox/")
    }

    func load(relativePath: String) throws -> WikiItem {
        let url = try safeURL(forRelativePath: relativePath)
        let text = try String(contentsOf: url, encoding: .utf8)
        return try FrontmatterCodec.decode(text, path: relativePath)
    }

    // MARK: 写入

    /// 新建条目：路径缺省落 `_inbox/<slug>-<id>.md`；目录可指定（move 走 move()）。
    @discardableResult
    func create(_ item: WikiItem, preferredDirectory dirRel: String? = "_inbox") throws -> WikiItem {
        try ensureLayout()
        var copy = item
        let dir = try sanitizedDir(dirRel ?? "_inbox")
        let targetDir = dir.isEmpty ? root : root.appending(path: dir, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: targetDir, withIntermediateDirectories: true)
        let fileName = "\(WikiSlug.make(item.title))-\(item.id).md"
        let rel = dir.isEmpty ? fileName : "\(dir)/\(fileName)"
        copy.path = rel
        try writeAtomically(FrontmatterCodec.encode(copy), to: targetDir.appending(path: fileName))
        return copy
    }

    /// 覆盖写既有条目（路径必须来自 load/scan；不存在则拒绝——不静默新建）。
    @discardableResult
    func update(_ item: WikiItem) throws -> WikiItem {
        guard !item.path.isEmpty else { throw FileStoreError.missingPath }
        let url = try safeURL(forRelativePath: item.path)
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw FileStoreError.notFound(item.path)
        }
        try writeAtomically(FrontmatterCodec.encode(item), to: url)
        return item
    }

    /// 移动到目录（目录不存在则创建——MCP move 的唯一建目录通道）。
    @discardableResult
    func move(_ item: WikiItem, toDirectory dirRel: String) throws -> WikiItem {
        let dir = try sanitizedDir(dirRel)
        let source = try safeURL(forRelativePath: item.path)
        guard FileManager.default.fileExists(atPath: source.path) else {
            throw FileStoreError.notFound(item.path)
        }
        let targetDir = dir.isEmpty ? root : root.appending(path: dir, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: targetDir, withIntermediateDirectories: true)
        let fileName = source.lastPathComponent
        let destination = targetDir.appending(path: fileName)
        var copy = item
        copy.path = dir.isEmpty ? fileName : "\(dir)/\(fileName)"
        if source.standardizedFileURL == destination.standardizedFileURL {
            return copy
        }
        if FileManager.default.fileExists(atPath: destination.path) {
            try FileManager.default.removeItem(at: destination) // id 唯一；同名即旧残影，直接顶掉
        }
        try FileManager.default.moveItem(at: source, to: destination)
        return copy
    }

    /// 删除 = 移入废纸篓（可恢复）。
    func delete(_ item: WikiItem) throws {
        let url = try safeURL(forRelativePath: item.path)
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw FileStoreError.notFound(item.path)
        }
        _ = try FileManager.default.trashItem(at: url, resultingItemURL: nil)
    }

    // MARK: Wiki 页（_wiki/<slug>.md；log.md 只追加）

    /// 读全部 Wiki 页（更新时间倒序）；读不出的计入 failures，不静默
    func scanPages() -> (pages: [WikiPage], failures: [(path: String, reason: String)]) {
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: wikiURL,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )) ?? []
        var pages: [WikiPage] = []
        var failures: [(path: String, reason: String)] = []
        for url in urls where url.pathExtension.lowercased() == "md" && url.lastPathComponent != WikiPageCodec.logFileName {
            let rel = "\(WikiPageCodec.directoryName)/\(url.lastPathComponent)"
            do {
                let text = try String(contentsOf: url, encoding: .utf8)
                try pages.append(WikiPageCodec.decode(text, slug: url.deletingPathExtension().lastPathComponent))
            } catch {
                failures.append((rel, String(describing: error)))
            }
        }
        pages.sort { ($0.updated, $0.slug) > ($1.updated, $1.slug) }
        return (pages, failures)
    }

    /// 写一页（新建或覆盖）：同卷原子写
    func writePage(_ page: WikiPage) throws {
        guard WikiPageCodec.isValidSlug(page.slug) else { throw WikiPageError.invalidSlug(page.slug) }
        try FileManager.default.createDirectory(at: wikiURL, withIntermediateDirectories: true)
        try writeAtomically(WikiPageCodec.encode(page), to: pageURL(page.slug))
    }

    /// 删一页 = 移入废纸篓（可恢复）
    func deletePage(slug: String) throws {
        guard WikiPageCodec.isValidSlug(slug) else { throw WikiPageError.invalidSlug(slug) }
        let url = pageURL(slug)
        guard FileManager.default.fileExists(atPath: url.path) else { throw WikiPageError.notFound(slug) }
        _ = try FileManager.default.trashItem(at: url, resultingItemURL: nil)
    }

    /// 日志追加一行（没有日志就先写表头）
    func appendWikiLog(_ line: String) throws {
        try FileManager.default.createDirectory(at: wikiURL, withIntermediateDirectories: true)
        let url = wikiURL.appending(path: WikiPageCodec.logFileName)
        let existing = (try? String(contentsOf: url, encoding: .utf8)) ?? WikiPageCodec.logHeader
        let separator = existing.isEmpty || existing.hasSuffix("\n") ? "" : "\n"
        try writeAtomically(existing + separator + line + "\n", to: url)
    }

    func readWikiLog() -> String? {
        try? String(contentsOf: wikiURL.appending(path: WikiPageCodec.logFileName), encoding: .utf8)
    }

    private func pageURL(_ slug: String) -> URL {
        wikiURL.appending(path: "\(slug).md")
    }

    // MARK: 来源列表（_sources/<来源>.json）

    /// 读一份来源列表；没有 = nil
    func readSourceList(named fileName: String) -> Data? {
        try? Data(contentsOf: sourcesURL.appending(path: fileName))
    }

    /// 写一份来源列表（覆盖）：同卷原子写
    func writeSourceList(_ data: Data, named fileName: String) throws {
        try FileManager.default.createDirectory(at: sourcesURL, withIntermediateDirectories: true)
        try data.write(to: sourcesURL.appending(path: fileName), options: .atomic)
    }

    // MARK: 图片

    /// 复制图片进 images/<id>.<ext>；返回相对路径；扩展名白名单外归一 .bin。
    func importImage(from source: URL, id: String, fileExtension ext: String?) throws -> String {
        try ensureLayout()
        let whitelist: Set = [
            "png", "jpg", "jpeg", "gif", "webp", "heic", "heif", "tiff", "bmp", "avif", "ico",
        ]
        let normalized = (ext ?? source.pathExtension).lowercased()
        let finalExt = whitelist.contains(normalized) ? normalized : "bin"
        let fileName = "\(id).\(finalExt)"
        let destination = imagesURL.appending(path: fileName)
        if FileManager.default.fileExists(atPath: destination.path) {
            try FileManager.default.removeItem(at: destination)
        }
        try FileManager.default.copyItem(at: source, to: destination)
        return "images/\(fileName)"
    }

    /// 字节直入 images/<id>.<ext>；返回相对路径。供拖拽设计图/分享扩展传图字节。
    func importImageData(_ data: Data, id: String, fileExtension ext: String?) throws -> String {
        try ensureLayout()
        let whitelist: Set = [
            "png", "jpg", "jpeg", "gif", "webp", "heic", "heif", "tiff", "bmp", "avif", "ico",
        ]
        let normalized = (ext ?? "png").lowercased()
        let finalExt = whitelist.contains(normalized) ? normalized : "bin"
        let fileName = "\(id).\(finalExt)"
        try data.write(to: imagesURL.appending(path: fileName), options: .atomic)
        return "images/\(fileName)"
    }

    /// 相对根解析资源路径（images/… 或附图）；拒绝逃逸根目录。
    func assetURL(forRelativeRef ref: String) -> URL? {
        let components = ref.split(separator: "/", omittingEmptySubsequences: true)
        guard !components.contains(".."), !ref.hasPrefix("/") else { return nil }
        return root.appending(path: ref)
    }

    // MARK: 内部

    private func relativePath(of url: URL) -> String {
        let rootPath = root.standardizedFileURL.path
        let filePath = url.standardizedFileURL.path
        var rel = String(filePath.dropFirst(rootPath.count))
        if rel.hasPrefix("/") {
            rel.removeFirst()
        }
        return rel
    }

    private func safeURL(forRelativePath rel: String) throws -> URL {
        guard !rel.isEmpty, !rel.hasPrefix("/") else { throw FileStoreError.unsafePath(rel) }
        let components = rel.split(separator: "/", omittingEmptySubsequences: true)
        guard !components.contains("..") else { throw FileStoreError.unsafePath(rel) }
        return root.appending(path: rel)
    }

    private func sanitizedDir(_ dirRel: String) throws -> String {
        guard let dir = WikiSlug.sanitizedDirectory(dirRel) else {
            throw FileStoreError.unsafePath(dirRel)
        }
        // _wiki/、_sources/ 不放条目：扫描会跳过它们，挪进去等于从库里消失
        guard !Self.isReserved(dir) else {
            throw FileStoreError.unsafePath(dirRel)
        }
        return dir
    }

    private static func isReserved(_ rel: String) -> Bool {
        rel.split(separator: "/").first.map { reservedDirectories.contains(String($0)) } ?? false
    }

    private func writeAtomically(_ text: String, to url: URL) throws {
        try Data(text.utf8).write(to: url, options: .atomic)
    }
}

nonisolated enum FileStoreError: Error, Equatable {
    case missingPath
    case notFound(String)
    case unsafePath(String)
    /// 库里已经有这个编号的条目，带它的路径
    case duplicate(String)
}

extension FileStoreError: LocalizedError {
    /// 界面弹窗走 error.localizedDescription：给能看懂的话，别是「(Curator.FileStoreError error 0.)」
    var errorDescription: String? {
        switch self {
        case .missingPath:
            "条目还没有对应的文件路径，无法写入。"
        case let .notFound(path):
            "找不到文件：\(path)（可能已在应用外被移动或删除）。"
        case let .unsafePath(path):
            "路径不合法，已拒绝访问：\(path)"
        case let .duplicate(path):
            "这个链接已经在资料库里了：\(path)"
        }
    }
}
