package dev.curator.reader.ui.pad

/**
 * Pad 双栏「换范围后选中项跟上列表」的判定（修订 15，纯函数；口径同 Mac 端 requirements §5.5 D2）：
 * 原选中项还在新列表里就不动；不在就选新列表第一条，详情随之切过去；新范围为空则清空选中（右栏回空态）。
 * 本来就没选中时不替用户选——启动、以及在空态下换范围，都不自动打开第一条（同 Mac「启动时不自动选中」）。
 */
sealed interface SelectionReconcile {
    /** 选中项不变 */
    data object Keep : SelectionReconcile

    /** 改选这一条（新列表的第一条） */
    data class Pick(val id: String) : SelectionReconcile

    /** 清空选中 */
    data object Clear : SelectionReconcile
}

/**
 * @param selectedId 此刻选中的条目；null = 没有选中
 * @param itemIds 新范围下已加载的条目 id（按列表顺序）
 */
fun reconcileSelection(selectedId: String?, itemIds: List<String>): SelectionReconcile = when {
    selectedId == null -> if (itemIds.isEmpty()) SelectionReconcile.Clear else SelectionReconcile.Keep
    itemIds.isEmpty() -> SelectionReconcile.Clear
    selectedId in itemIds -> SelectionReconcile.Keep
    else -> SelectionReconcile.Pick(itemIds.first())
}
