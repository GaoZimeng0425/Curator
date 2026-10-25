import SwiftUI

/// 详情页 tab:概览 / 笔记 / 收录记录。头部与状态控件常驻,tab 只切换内容区。
enum DetailTab: String, CaseIterable, Identifiable {
    case overview = "概览"
    case note = "笔记"
    case appearances = "收录记录"

    var id: String { rawValue }
}

struct ProjectDetailView: View {
    @Environment(AppModel.self) private var model
    @Environment(LibraryStore.self) private var library
    @Environment(UserStateStore.self) private var states

    @State private var tab: DetailTab = .overview
    @State private var noteText = ""
    @State private var noteSaveTask: Task<Void, Never>?

    private var project: Project? {
        model.selectedKey.flatMap { library.project($0) }
    }

    var body: some View {
        if let project {
            detail(project)
        } else {
            EmptyStateView(
                symbol: "sidebar.leading",
                title: "未选择项目",
                message: "在列表中选择一个项目查看详情"
            )
        }
    }

    private func detail(_ p: Project) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header(p)
                    .padding(.bottom, 12)
                controls(p)
                    .padding(.bottom, 14)
                tabPicker
                    .padding(.bottom, 14)
                Divider()
                    .padding(.bottom, 20)

                switch tab {
                case .overview:
                    DeferredRender(resetKey: p.key) {
                        overview(p)
                    }
                case .note:
                    noteSection(p)
                case .appearances:
                    appearancesSection(p)
                }
            }
            .padding(28)
            .frame(maxWidth: 640, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle(p.name)
        .task(id: p.key) {
            noteSaveTask?.cancel()
            noteText = states.state(p.key)?.note ?? ""
        }
    }

    private var tabPicker: some View {
        HStack {
            Picker("视图", selection: $tab) {
                ForEach(DetailTab.allCases) { tab in
                    Text(tab.rawValue).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .frame(width: 300)
            Spacer()
        }
    }

    private func overview(_ p: Project) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let v = p.summary { section("简介") { RichText(v) } }
            if let v = p.highlights { section("亮点") { RichText(v) } }
            if let v = p.recentActivity { section("最近动态") { RichText(v) } }
            if let v = p.collectorNote { section("注意") { RichText(v) } }
            if let v = p.whyFollow { section("为什么关注") { RichText(v) } }
            if !p.tags.isEmpty { section("标签") { tagsLine(p) } }
        }
    }

    // MARK: 头部

    private func header(_ p: Project) -> some View {
        HStack(alignment: .top, spacing: 14) {
            ProjectAvatar(
                project: p,
                size: 44,
                status: states.status(p.key)
            )
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text(p.name)
                        .font(.system(size: 22, weight: .bold))
                        .textSelection(.enabled)
                    Spacer()
                    favoriteButton(p)
                }
                if let tagline = nonEmpty(p.tagline ?? p.oneLiner) {
                    Text(tagline)
                        .font(.system(size: 14))
                        .foregroundStyle(.secondary)
                }
                metaStrip(p)
            }
        }
    }

    /// 来源 · 热度 · 定价 · 收录区间 · 更新,圆点分隔的一行小字。
    private func metaStrip(_ p: Project) -> some View {
        HStack(spacing: 8) {
            ForEach(p.sources, id: \.self) { SourceBadge(source: $0) }
            if let star = p.starDisplay {
                metaIcon("star.fill", Design.starColor, star)
            }
            if let votes = p.votes {
                metaIcon("bolt", Design.starColor, "\(votes) 票")
            }
            if let pricing = p.pricing {
                metaIcon("tag", .secondary, pricing)
            }
            if !collectedRangeLabel(p).isEmpty {
                metaText("收录 \(collectedRangeLabel(p))")
            }
            if let updated = p.lastUpdated {
                metaText("仓库更新 \(updated)")
            }
        }
        .font(.caption)
    }

    private func metaIcon(_ symbol: String, _ color: Color, _ text: String) -> some View {
        HStack(spacing: 3) {
            Image(systemName: symbol)
                .font(.system(size: 9))
                .foregroundStyle(color)
            Text(text)
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
    }

    private func metaText(_ text: String) -> some View {
        Text(text)
            .monospacedDigit()
            .foregroundStyle(.secondary)
    }

    // MARK: 控制行

    private func controls(_ p: Project) -> some View {
        HStack(spacing: 10) {
            statusPicker(p)
            Spacer()
            openMenu(p)
        }
    }

    /// 原生分段控件:未定/想试/已装/在用/放弃,点「未定」即清除状态。
    private func statusPicker(_ p: Project) -> some View {
        Picker(
            "状态",
            selection: Binding<Int>(
                get: {
                    guard let status = states.status(p.key) else { return -1 }
                    return ProjectStatus.allCases.firstIndex(of: status) ?? -1
                },
                set: { index in
                    if index >= 0, index < ProjectStatus.allCases.count {
                        states.setStatus(ProjectStatus.allCases[index], for: p.key)
                    } else {
                        states.clearStatus(for: p.key)
                    }
                }
            )
        ) {
            Text("未定").tag(-1)
            ForEach(Array(ProjectStatus.allCases.enumerated()), id: \.offset) { index, status in
                Text(status.rawValue).tag(index)
            }
        }
        .pickerStyle(.segmented)
        .frame(width: 330)
    }

    private func openMenu(_ p: Project) -> some View {
        Menu {
            let github = p.githubURL ?? (p.primaryURL.contains("producthunt.com") ? nil : p.primaryURL)
            if let github {
                Button("GitHub 仓库") { LinkOpener.open(github) }
            }
            if p.primaryURL.contains("producthunt.com") {
                Button("Product Hunt 页") { LinkOpener.open(p.primaryURL) }
            }
            if let site = p.websiteURL {
                Button("官网") { LinkOpener.open(site) }
            }
        } label: {
            Label("打开", systemImage: "arrow.up.right.square")
        }
        .fixedSize()
        .help("打开链接")
    }

    private func favoriteButton(_ p: Project) -> some View {
        Button {
            states.toggleFavorite(p.key)
        } label: {
            Image(systemName: states.isFavorite(p.key) ? "star.fill" : "star")
                .font(.title3)
                .foregroundStyle(states.isFavorite(p.key) ? Design.starColor : .secondary)
        }
        .buttonStyle(.borderless)
        .help("收藏")
    }

    // MARK: 分节

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .tracking(0.8)
                .foregroundStyle(.tertiary)
            content()
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .lineSpacing(5)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.bottom, 20)
    }

    private func noteSection(_ p: Project) -> some View {
        section("笔记") {
            ZStack(alignment: .topLeading) {
                TextEditor(text: $noteText)
                    .font(.system(size: 13))
                    .frame(minHeight: 72)
                    .scrollContentBackground(.hidden)
                if noteText.isEmpty {
                    Text("为什么关注、试用记录、安装方式…")
                        .font(.system(size: 13))
                        .foregroundStyle(.tertiary)
                        .padding(.top, 8)
                        .padding(.leading, 6)
                        .allowsHitTesting(false)
                }
            }
            .padding(8)
            .background(.quinary, in: RoundedRectangle(cornerRadius: 6))
            .onChange(of: noteText) { _, new in
                scheduleNoteSave(new, for: p.key)
            }
        }
    }

    private func appearancesSection(_ p: Project) -> some View {
        section("收录记录") {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(p.entries.reversed()) { entry in
                    HStack(spacing: 8) {
                        SourceBadge(source: entry.source)
                        Text(entry.collectedLabel)
                            .monospacedDigit()
                        Text(entry.oneLiner ?? entry.tagline ?? "")
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                        Spacer()
                        Button {
                            LinkOpener.open(entry.primaryURL)
                        } label: {
                            Image(systemName: "arrow.up.right.square")
                        }
                        .buttonStyle(.borderless)
                        .help(entry.primaryURL)
                    }
                    .font(.caption)
                }
            }
        }
    }

    private func tagsLine(_ p: Project) -> some View {
        Text(p.tags.joined(separator: " · "))
            .foregroundStyle(.secondary)
    }

    // MARK: 杂项

    private func nonEmpty(_ s: String?) -> String? {
        guard let s, !s.isEmpty else { return nil }
        return s
    }

    private func collectedRangeLabel(_ p: Project) -> String {
        let labels = p.entries.compactMap(\.collectedLabel)
        guard let first = labels.first, let last = labels.last else { return "" }
        return first == last ? first : "\(first) – \(last)"
    }

    private func scheduleNoteSave(_ text: String, for key: String) {
        noteSaveTask?.cancel()
        noteSaveTask = Task {
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            states.setNote(text, for: key)
        }
    }
}
