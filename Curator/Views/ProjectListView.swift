import SwiftUI

struct ProjectListView: View {
    @Environment(AppModel.self) private var model
    @Environment(LibraryStore.self) private var library
    @Environment(UserStateStore.self) private var states

    /// 邮件契约:收件箱成员取"进入时"的快照——浏览期间点过的行只是未读点消失、
    /// 行本身留在列表里;离开再进入才重算(视图只在收件箱挂载,卸载即丢快照)。
    @State private var inboxSnapshot: [String]?

    private var projects: [Project] {
        guard model.section == .inbox, let snapshot = inboxSnapshot else {
            return LibraryQuery.projects(
                section: model.section,
                projects: library.projects,
                states: states,
                search: model.searchText,
                tag: model.tagFilter,
                sort: model.sortOrder
            )
        }
        return LibraryQuery.inboxVisitList(
            snapshot: snapshot,
            projects: library.projects,
            states: states,
            search: model.searchText
        )
    }

    private var searchActive: Bool {
        !model.searchText.trimmingCharacters(in: .whitespaces).isEmpty || model.tagFilter != nil
    }

    var body: some View {
        @Bindable var model = model
        let projects = projects  // body 内只求值一次,避免多处引用反复过滤排序
        List(selection: viewSelectionBinding) {
            if model.section == .inbox {
                Section {
                    ForEach(projects) { project in
                        row(project)
                    }
                } header: {
                    Text("点开即已阅离箱 · ⌘1 想试 · ⌘2 已装 · ⌘3 放弃")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            } else {
                ForEach(projects) { project in
                    row(project)
                }
            }
        }
        .listStyle(.inset)
        .overlay {
            if projects.isEmpty {
                EmptyStateView(section: model.section, searchActive: searchActive)
            }
        }
        .task {
            if model.section == .inbox, inboxSnapshot == nil {
                inboxSnapshot = LibraryQuery.projects(
                    section: .inbox,
                    projects: library.projects,
                    states: states,
                    sort: model.sortOrder
                ).map(\.key)
            }
        }
    }

    /// 选中即已阅:List 选中(点击或方向键)走 model.view。
    private var viewSelectionBinding: Binding<String?> {
        Binding(
            get: { model.selectedKey },
            set: { newValue in
                if let key = newValue {
                    model.view(key, states: states)
                } else {
                    model.selectedKey = nil
                }
            }
        )
    }

    private func row(_ project: Project) -> some View {
        ProjectRow(
            project: project,
            state: states.state(project.key),
            unread: !states.isTriaged(project.key)
        )
            .tag(project.key)
            .contextMenu {
                ProjectContextMenu(project: project)
            }
    }

}

/// 列表行右键菜单:状态、收藏、打开。(点开即已阅,无需"忽略"项)
struct ProjectContextMenu: View {
    let project: Project
    @Environment(UserStateStore.self) private var states

    var body: some View {
        ForEach(ProjectStatus.allCases) { status in
            Button {
                states.setStatus(status, for: project.key)
            } label: {
                Label(status.rawValue, systemImage: status.symbol)
            }
        }
        if states.status(project.key) != nil {
            Button("清除状态") {
                states.clearStatus(for: project.key)
            }
        }
        Divider()
        if states.isTriaged(project.key) {
            Button("标为未读") {
                states.markUnread(project.key)
            }
        }
        Divider()
        Button {
            states.toggleFavorite(project.key)
        } label: {
            Label(
                states.isFavorite(project.key) ? "取消收藏" : "收藏",
                systemImage: "star"
            )
        }
        Divider()
        Button {
            LinkOpener.open(project.primaryURL)
        } label: {
            Label("打开主链接", systemImage: "arrow.up.right.square")
        }
    }
}
