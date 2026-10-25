import SwiftUI

/// 画廊主场 + 抽屉式详情:点选项目时从右缘滑出、盖在列表上方、带遮罩,
/// 列表布局不动(不挤窄、不重排);Esc / 点遮罩 / 再点同一项 关闭。
struct MainSplitView: View {
    @Environment(AppModel.self) private var model
    @Environment(LibraryStore.self) private var library
    @State private var columnVisibility: NavigationSplitViewVisibility = .all

    var body: some View {
        @Bindable var model = model
        NavigationSplitView(columnVisibility: $columnVisibility) {
            SidebarView()
                .navigationSplitViewColumnWidth(min: 190, ideal: 215)
        } detail: {
            Group {
                if model.section == .inbox {
                    ProjectListView()
                } else {
                    GalleryView()
                }
            }
            .overlay {
                if model.selectedKey != nil {
                    drawer
                }
            }
            .animation(.easeOut(duration: 0.2), value: model.selectedKey)
            .onExitCommand {
                model.selectedKey = nil
            }
        }
        .navigationTitle(model.section.title)
        .searchable(
            text: $model.searchText,
            placement: .toolbar,
            prompt: "搜索名称、标签、笔记"
        )
        .toolbar {
            ToolbarItemGroup {
                Menu {
                    Picker("排序", selection: $model.sortOrder) {
                        ForEach(ProjectSortOrder.allCases) { order in
                            Text(order.rawValue).tag(order)
                        }
                    }
                } label: {
                    Label("排序", systemImage: "arrow.up.arrow.down")
                }
                Button {
                    library.scan()
                } label: {
                    Label("重新扫描", systemImage: "arrow.clockwise")
                }
                .help("重新扫描三本手册")
            }
        }
    }

    // MARK: 右缘抽屉

    private var drawer: some View {
        ZStack(alignment: .trailing) {
            Color.primary.opacity(0.2)
                .onTapGesture {
                    model.selectedKey = nil
                }
            ProjectDetailView()
                .padding(.top, 6)
                .frame(maxWidth: 480)
                .frame(maxHeight: .infinity)
                .background(
                    Rectangle()
                        .fill(Color(nsColor: .windowBackgroundColor))
                        .shadow(color: .black.opacity(0.25), radius: 20, x: -4, y: 0)
                )
                .overlay(alignment: .topTrailing) {
                    Button {
                        model.selectedKey = nil
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title3)
                            .foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.borderless)
                    .padding(10)
                    .help("关闭 (Esc)")
                }
                .transition(.move(edge: .trailing).combined(with: .opacity))
        }
    }
}
