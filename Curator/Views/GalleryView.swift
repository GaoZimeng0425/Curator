import SwiftUI

/// 画廊主场:自适应卡片网格。点击卡片以浮层展开详情(Esc 或点遮罩关闭),
/// 不离开画廊;⌘1-4 在浮层上照常打标。
struct GalleryView: View {
    @Environment(AppModel.self) private var model
    @Environment(LibraryStore.self) private var library
    @Environment(UserStateStore.self) private var states

    private var projects: [Project] {
        LibraryQuery.projects(
            section: model.section,
            projects: library.projects,
            states: states,
            search: model.searchText,
            sort: model.sortOrder
        )
    }

    private var searchActive: Bool {
        !model.searchText.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        ScrollView {
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 340, maximum: 480), spacing: 16)],
                spacing: 16
            ) {
                ForEach(projects) { project in
                    ProjectCard(
                        project: project,
                        state: states.state(project.key),
                        selected: model.selectedKey == project.key
                    )
                    .onTapGesture {
                        if model.selectedKey == project.key {
                            model.selectedKey = nil
                        } else {
                            model.view(project.key, states: states)
                        }
                    }
                    .contextMenu {
                        ProjectContextMenu(project: project)
                    }
                }
            }
            .padding(24)
        }
        .overlay {
            if projects.isEmpty {
                EmptyStateView(section: model.section, searchActive: searchActive)
            }
        }
    }
}
