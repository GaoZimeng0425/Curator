import SwiftUI

/// Mail 式侧栏:小图标行,标签作为一个"邮箱列表"分区出现。
struct SidebarView: View {
    @Environment(AppModel.self) private var model
    @Environment(LibraryStore.self) private var library
    @Environment(UserStateStore.self) private var states

    private var inboxCount: Int {
        LibraryQuery.inboxCount(library.projects, states: states)
    }

    /// 高频标签进侧栏;数量太多会淹没邮箱列表,截前 12 个。
    private var topTags: [(tag: String, count: Int)] {
        Array(LibraryQuery.tagCounts(library.projects).prefix(12))
    }

    var body: some View {
        @Bindable var model = model
        List(selection: $model.section) {
            Section("审阅") {
                // 不用 .badge():macOS List 的 badge 行会吞点击(实测点不进收件箱),
                // 计数改为行内尾随小字,与标签行同款
                row(.inbox, trailing: "\(inboxCount)")
            }
            Section("资料库") {
                row(.all)
                row(.recent)
                ForEach(Source.allCases) { source in
                    row(.source(source))
                }
            }
            Section("标签") {
                ForEach(topTags, id: \.tag) { item in
                    tagRow(item.tag, count: item.count)
                }
            }
            Section("状态") {
                row(.favorites)
                ForEach(ProjectStatus.allCases) { status in
                    row(.status(status))
                }
            }
        }
        .listStyle(.sidebar)
        .navigationTitle("Curator")
    }

    private func row(_ section: LibrarySection, trailing: String? = nil) -> some View {
        Label {
            HStack {
                Text(section.title)
                Spacer()
                if let trailing {
                    Text(trailing)
                        .font(.system(size: 10))
                        .monospacedDigit()
                        .foregroundStyle(.tertiary)
                }
            }
        } icon: {
            Image(systemName: section.symbol)
        }
        .font(.system(size: 13))
        .imageScale(.small)
        .tag(section)
    }

    private func tagRow(_ tag: String, count: Int) -> some View {
        Label {
            HStack {
                Text(tag).lineLimit(1)
                Spacer()
                Text("\(count)")
                    .font(.system(size: 10))
                    .monospacedDigit()
                    .foregroundStyle(.tertiary)
            }
        } icon: {
            Image(systemName: "tag")
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
        }
        .font(.system(size: 13))
        .tag(LibrarySection.tag(tag))
        .help("标签:\(tag)(\(count) 个项目)")
    }
}
