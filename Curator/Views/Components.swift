import SwiftUI
import Kingfisher

// MARK: - 徽标

/// 项目头像:优先取 GitHub 仓库所有者头像(公开 URL,AsyncImage 懒加载),
/// PH 无仓库或离线时回退首字母方片;状态以右下角圆点呈现。
struct ProjectAvatar: View {
    let project: Project
    var size: CGFloat = 36
    var status: ProjectStatus?

    private var source: Source {
        project.entries.last?.source ?? .macOS
    }

    private var ownerAvatarURL: URL? {
        let repo = project.githubURL
            ?? (project.primaryURL.contains("github.com") ? project.primaryURL : nil)
        guard let repo else { return nil }
        let parts = URLNormalizer.key(repo).split(separator: "/")
        guard parts.count >= 2 else { return nil }
        let owner = parts[1]
        guard !owner.isEmpty else { return nil }
        return URL(string: "https://github.com/\(owner).png?size=\(Int(size * 2))")
    }

    var body: some View {
        Group {
            if let url = ownerAvatarURL {
                KFImage(url)
                    .placeholder { monogram }
                    .setProcessor(
                        DownsamplingImageProcessor(size: CGSize(width: size * 2, height: size * 2))
                    )
                    .cacheOriginalImage(false)
                    .cancelOnDisappear(true)
                    .fade(duration: 0.15)
                    .resizable()
                    .scaledToFill()
            } else {
                monogram
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.27, style: .continuous))
        .overlay(alignment: .bottomTrailing) {
            if let status {
                Circle()
                    .fill(Design.statusColor(status))
                    .frame(width: size * 0.26)
                    .overlay(
                        Circle().strokeBorder(
                            Color(nsColor: .windowBackgroundColor), lineWidth: 1.5
                        )
                    )
                    .offset(x: size * 0.04, y: size * 0.04)
            }
        }
        .help(source.rawValue)
    }

    private var monogram: some View {
        let color = Design.sourceColor(source)
        let radius = size * 0.27
        return ZStack {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(color.opacity(0.14))
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(color.opacity(0.28), lineWidth: 0.8)
            Text(String(project.name.prefix(1)).uppercased())
                .font(.system(size: size * 0.42, weight: .semibold))
                .foregroundStyle(color)
        }
    }
}

struct SourceBadge: View {
    let source: Source

    var body: some View {
        HStack(spacing: 3) {
            Circle().fill(Design.sourceColor(source)).frame(width: 5, height: 5)
            Text(source.rawValue)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

/// 行内多源收录信号:两个 4pt 圆点,hover 说明。
struct MultiSourceDots: View {
    let sources: [Source]

    var body: some View {
        HStack(spacing: 2) {
            ForEach(sources, id: \.self) { source in
                Circle().fill(Design.sourceColor(source)).frame(width: 4, height: 4)
            }
        }
        .help("多源收录:\(sources.map(\.rawValue).joined(separator: " + "))")
    }
}

// MARK: - 空状态

struct EmptyStateView: View {
    let symbol: String
    let title: String
    let message: String
    @Environment(LibraryStore.self) private var library

    init(symbol: String, title: String, message: String) {
        self.symbol = symbol
        self.title = title
        self.message = message
    }

    init(section: LibrarySection, searchActive: Bool = false) {
        if searchActive {
            self.init(
                symbol: "magnifyingglass",
                title: "没有匹配的项目",
                message: "换个关键词,或清除标签筛选"
            )
        } else {
            switch section {
            case .inbox:
                self.init(
                    symbol: "tray",
                    title: "收件箱已清零",
                    message: "每晚收集后,新项目会自动出现在这里"
                )
            case .favorites:
                self.init(symbol: "star", title: "还没有收藏", message: "在项目上点星标即可收藏")
            case .status(.wantToTry):
                self.init(symbol: "bookmark", title: "还没有想试的项目", message: "审阅收件箱时标记「想试」")
            case .status(.installed):
                self.init(symbol: "arrow.down.circle", title: "还没有已装的项目", message: "装好后标「已装」,用起来再转「在用」")
            case .status(.inUse):
                self.init(symbol: "checkmark.circle", title: "还没有在用的项目", message: "长期留下的标「在用」")
            case .status(.dropped):
                self.init(symbol: "xmark.circle", title: "还没有放弃的项目", message: "不合适就标「放弃」,留个记录")
            default:
                self.init(symbol: section.symbol, title: "暂无项目", message: "确认手册目录配置后重新扫描")
            }
        }
    }

    var body: some View {
        if library.permissionDenied {
            permissionCard
        } else {
            normalCard
        }
    }

    private var normalCard: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(.quaternary)
            Text(title).font(.headline)
            Text(message)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: 340)
        .padding(24)
    }

    /// 手册目录被系统隐私权限挡住时,给可操作的出口而不是假装"暂无项目"。
    private var permissionCard: some View {
        VStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(Design.starColor)
            Text("无法读取手册目录").font(.headline)
            Text("macOS 没有放行「文稿」读取权限。允许 Curator 访问后重新扫描即可,数据都在。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            VStack(alignment: .leading, spacing: 3) {
                ForEach(library.diagnostics, id: \.self) { line in
                    Text("· " + line)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
            HStack {
                Button {
                    SystemSettings.openPrivacyFilesAndFolders()
                } label: {
                    Label("打开隐私设置", systemImage: "lock.shield")
                }
                Button {
                    library.scan()
                } label: {
                    Label("重新扫描", systemImage: "arrow.clockwise")
                }
            }
            .controlSize(.regular)
            .padding(.top, 4)
        }
        .frame(maxWidth: 400)
        .padding(24)
    }
}

enum SystemSettings {
    /// 隐私与安全性 → 文件与文件夹。
    static func openPrivacyFilesAndFolders() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AppBundles") {
            NSWorkspace.shared.open(url)
        }
    }
}

// MARK: - 富文本(md 行内语法)

/// 行内 markdown(粗体/链接)用系统 AttributedString 渲染。
/// 解析只发生在详情内容区(DeferredRender 之后),不阻塞点击开面板。
struct RichText: View {
    let text: String

    init(_ text: String?) {
        self.text = text ?? ""
    }

    var body: some View {
        if let attributed = try? AttributedString(
            markdown: text,
            options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        ) {
            Text(attributed)
        } else {
            Text(text)
        }
    }
}

/// 点击零延迟的骨架:重内容(长文 markdown/大段布局)首帧先画骨架,
/// 下一帧再上真内容——渲染可以慢,点击不能慢。id 变化(切换项目)时重新走一遍。
struct DeferredRender<Content: View>: View {
    @State private var ready = false
    let resetKey: String
    private let content: Content

    init(resetKey: String, @ViewBuilder content: () -> Content) {
        self.resetKey = resetKey
        self.content = content()
    }

    var body: some View {
        Group {
            if ready {
                content
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(0..<3, id: \.self) { block in
                        VStack(alignment: .leading, spacing: 6) {
                            RoundedRectangle(cornerRadius: 3)
                                .fill(.quaternary)
                                .frame(width: 48, height: 9)
                            RoundedRectangle(cornerRadius: 3)
                                .fill(.quinary.opacity(0.8))
                                .frame(height: 12)
                            RoundedRectangle(cornerRadius: 3)
                                .fill(.quinary.opacity(0.5))
                                .frame(width: 230, height: 12)
                        }
                        .padding(.bottom, block < 2 ? 10 : 0)
                    }
                }
                .padding(.top, 4)
            }
        }
        .task(id: resetKey) {
            ready = false
            try? await Task.sleep(for: .milliseconds(40))
            ready = true
        }
    }
}

// MARK: - 打开外链

enum LinkOpener {
    static func open(_ urlString: String) {
        guard let url = URL(string: urlString) else { return }
        NSWorkspace.shared.open(url)
    }
}
