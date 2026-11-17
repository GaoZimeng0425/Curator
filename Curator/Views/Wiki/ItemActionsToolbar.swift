import SwiftUI

// MARK: - 条目动作工具栏组（打开 / 拷贝 / 编辑 / 删除；编辑中换成「完成」）

//
// 列表模式由详情挂、网格模式由网格挂（工具栏顺序固定，不随详情浮层收起展开变化）。
// 编辑状态由调用方持有：网格模式下编辑按钮在网格工具栏、编辑表单在详情浮层里，两边共用一份。
// 没有选中条目时整组照常出现、置灰，工具栏不跳。

struct ItemActionsToolbar: ToolbarContent {
    let item: WikiItem?
    @Binding var isEditing: Bool
    let onOpen: (URL) -> Void
    let onCopy: (URL) -> Void
    let onEdit: () -> Void
    let onDelete: (WikiItem) -> Void

    private var pageURL: URL? {
        item?.url.flatMap(URL.init(string:))
    }

    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            if isEditing {
                Button {
                    isEditing = false
                } label: {
                    Label("完成", systemImage: "checkmark")
                }
                .help("完成编辑")
                .accessibilityIdentifier("wiki-detail-edit-done")
            } else {
                Button {
                    if let pageURL {
                        onOpen(pageURL)
                    }
                } label: {
                    Label("打开原链接", systemImage: "safari")
                }
                .help("打开原链接（↩）")
                .disabled(pageURL == nil)
                .accessibilityIdentifier("wiki-detail-open")

                Button {
                    if let pageURL {
                        onCopy(pageURL)
                    }
                } label: {
                    Label("拷贝链接", systemImage: "link")
                }
                .help("拷贝链接")
                .disabled(pageURL == nil)
                .accessibilityIdentifier("wiki-detail-copy")

                Button(action: onEdit) {
                    Label("编辑", systemImage: "pencil")
                }
                .help("编辑标题、描述、标签、笔记与正文")
                .disabled(item == nil)
                .accessibilityIdentifier("wiki-detail-edit-toggle")
            }
            Button(role: .destructive) {
                if let item {
                    onDelete(item)
                }
            } label: {
                Label("移到废纸篓", systemImage: "trash")
            }
            .help("移到废纸篓")
            .disabled(item == nil)
            .accessibilityIdentifier("wiki-detail-delete")
        }
    }
}
