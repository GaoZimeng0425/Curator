package dev.curator.reader.ui.pad

/**
 * Pad 双栏「换范围后选中项跟上列表」的判定（修订 15，纯函数；口径同 Mac 端 requirements §5.5 D2）：
 * 原选中项还在新列表里就不动；不在、或新范围为空，就清空选中（右栏回空态）。
 * 任何情况下都不替用户选（2026-12-01 用户裁决「永远不自动选, 什么情况下都不应该自动选」）：不选新列表第一条，启动时也不选。
 */
sealed interface SelectionReconcile {
    /** 选中项不变 */
    data object Keep : SelectionReconcile

    /** 清空选中 */
    data object Clear : SelectionReconcile
}

/**
 * @param selectedId 此刻选中的条目；null = 没有选中
 * @param itemIds 新范围下已加载的条目 id（按列表顺序）
 */
fun reconcileSelection(selectedId: String?, itemIds: List<String>): SelectionReconcile = when {
    selectedId == null -> if (itemIds.isEmpty()) SelectionReconcile.Clear else SelectionReconcile.Keep
    selectedId in itemIds -> SelectionReconcile.Keep
    else -> SelectionReconcile.Clear
}
