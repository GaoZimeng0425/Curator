import Foundation
import Observation

/// 三本手册的只读内存镜像:启动/目录变化时全量重扫,毫秒级,不做增量。
/// md 文件是事实来源,本类型永不写它们。
@Observable
@MainActor
final class LibraryStore {
    private(set) var projects: [Project] = []
    private(set) var entryCount = 0
    private(set) var lastScanAt: Date?
    private(set) var diagnostics: [String] = []
    /// 任一手册目录因系统隐私权限被拒(区别于目录不存在,提示语和修法不同)。
    private(set) var permissionDenied = false

    private static let rootDefaultsKey = "libraryRootPath"

    var rootURL: URL {
        didSet {
            guard oldValue != rootURL else { return }
            UserDefaults.standard.set(rootURL.path, forKey: Self.rootDefaultsKey)
            byKey = nil
            scan()
            startWatching()
        }
    }

    private var byKey: [String: Project]?
    private var watchers: [DirectoryWatcher] = []
    private var rescanTask: Task<Void, Never>?

    init() {
        if let path = UserDefaults.standard.string(forKey: Self.rootDefaultsKey) {
            rootURL = URL(fileURLWithPath: path)
        } else {
            rootURL = URL(fileURLWithPath: Self.defaultRootPath)
        }
    }

    static var defaultRootPath: String {
        NSHomeDirectory() + "/Documents/Learn/macos"
    }

    func project(_ key: String) -> Project? {
        if let byKey {
            return byKey[key]
        }
        return projects.first { $0.key == key }
    }

    func scan() {
        var entries: [ProjectEntry] = []
        var diagnostics: [String] = []
        var permissionDenied = false
        for source in Source.allCases {
            let dir = rootURL.appendingPathComponent(source.handbookDirectoryName, isDirectory: true)
            let files: [URL]
            do {
                files = try FileManager.default.contentsOfDirectory(
                    at: dir, includingPropertiesForKeys: nil
                )
            } catch let error as NSError where error.code == NSFileReadNoPermissionError {
                diagnostics.append("无读取权限(系统隐私设置未放行):\(source.handbookDirectoryName)/")
                permissionDenied = true
                continue
            } catch {
                diagnostics.append("目录不存在:\(source.handbookDirectoryName)/")
                continue
            }
            let dailyFiles = files
                .filter { Self.isDailyReport($0) }
                .sorted { $0.lastPathComponent < $1.lastPathComponent }
            if dailyFiles.isEmpty {
                diagnostics.append("\(source.handbookDirectoryName)/:没有可解析的日报文件")
            }
            for file in dailyFiles {
                guard let text = try? String(contentsOf: file, encoding: .utf8) else {
                    diagnostics.append("\(source.handbookDirectoryName)/\(file.lastPathComponent):读取失败")
                    continue
                }
                let parsed = DailyReportParser.parse(
                    markdown: text, fileName: file.lastPathComponent, source: source
                )
                if parsed.isEmpty {
                    diagnostics.append("\(source.handbookDirectoryName)/\(file.lastPathComponent):解析出 0 条")
                }
                entries.append(contentsOf: parsed)
            }
        }
        projects = LibraryBuilder.buildProjects(from: entries)
        entryCount = entries.count
        lastScanAt = .now
        self.diagnostics = diagnostics
        self.permissionDenied = permissionDenied
        byKey = Dictionary(projects.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
    }

    func startWatching() {
        watchers = Source.allCases.map { source in
            let dir = rootURL.appendingPathComponent(source.handbookDirectoryName, isDirectory: true)
            return DirectoryWatcher(url: dir) { [weak self] in
                MainActor.assumeIsolated { self?.scheduleRescan() }
            }
        }
    }

    private func scheduleRescan() {
        rescanTask?.cancel()
        rescanTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            self?.scan()
        }
    }

    private static func isDailyReport(_ url: URL) -> Bool {
        url.lastPathComponent.range(
            of: #"^\d{4}-\d{2}-\d{2}\.md$"#, options: .regularExpression
        ) != nil
    }

    /// 供启动自检(--curator-dump-stats)与状态栏展示。
    var summaryDescription: String {
        var lines = ["项目 \(projects.count) 个 / 收录条目 \(entryCount) 条"]
        for source in Source.allCases {
            let projectCount = projects.filter { p in
                p.entries.contains { $0.source == source }
            }.count
            let entryCount = projects.reduce(0) { $0 + $1.entries.filter { $0.source == source }.count }
            lines.append("\(source.rawValue):\(entryCount) 条收录 → \(projectCount) 个项目")
        }
        let merged = projects.filter { $0.sources.count > 1 }
        if !merged.isEmpty {
            let names = merged.map(\.name).joined(separator: "、")
            lines.append("跨源合并 \(merged.count) 个:\(names)")
        }
        if !diagnostics.isEmpty {
            lines.append("诊断:\(diagnostics.joined(separator: ";"))")
        }
        return lines.joined(separator: "\n")
    }
}
