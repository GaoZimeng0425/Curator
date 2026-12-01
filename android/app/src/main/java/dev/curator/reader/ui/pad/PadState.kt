package dev.curator.reader.ui.pad

import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.saveable.Saver
import androidx.compose.runtime.saveable.listSaver

/** pad 双栏的左栏此刻显示什么（修订 15） */
enum class PadPane {
    /** 库列表 */
    Library,

    /** 侧栏（点 ☰ 原地换上，← 回到打开它之前的那一栏） */
    Sidebar,

    /** 搜索 */
    Search,

    /** 某个来源的条目列表 */
    Source,

    /** Wiki 页列表（2026-12-01：Mac 能看的手机也要能看）；右栏是选中的那一页 */
    Wiki,
}

/**
 * pad 双栏的界面状态（修订 15）：记在 ReaderApp 根上、saveable——旋转、跨 840 断点、以及在手机形态与双栏之间
 * 来回切都不丢（同 herdr-chat-bridge 的 shell 状态）。选中项不走路由：双栏常显列表，没有「返回列表」这一步，
 * 系统返回键不被它占去。只管界面；条目与来源的数据仍在各自的 ViewModel 里。
 */
@Stable
class PadState {
    /** 右栏正打开的库条目；null = 右栏空态。手机形态点开一条时也记在这里——拉宽成双栏它就是右栏的选中项 */
    var selectedId by mutableStateOf<String?>(null)

    var pane by mutableStateOf(PadPane.Library)

    /** 打开侧栏之前左栏是哪一栏：侧栏的 ← 回到它（库列表，或来源列表） */
    var sidebarFrom by mutableStateOf(PadPane.Library)

    /** pane == Source 时：左栏正列着哪个来源（来源 id，如 bilibili / dia） */
    var sourceId by mutableStateOf<String?>(null)

    /** 来源态右栏正打开的是「已在库」的那一条——记它在库里的 id，右栏显示库详情 */
    var sourceLibraryId by mutableStateOf<String?>(null)

    /** 来源态右栏正在预览的那一条（未收藏的来源条目）的 id */
    var sourcePreviewId by mutableStateOf<String?>(null)

    /** 右栏正显示设置：点左栏任一条目、或点了侧栏的任一范围行，就让位回去 */
    var settingsOpen by mutableStateOf(false)

    /** pane == Wiki 时：右栏正看的那一页的页名 */
    var wikiSlug by mutableStateOf<String?>(null)

    /**
     * 右栏此刻该显示的库条目：来源态下是「已在库」的那一条，否则是库的选中项。
     * 右栏与手机详情页都认它——两种形态来回切时，看的始终是你最后点开的那一条
     * （2026-12-01：此前来源态下手机上又点开了别的条目，拉宽后左栏记着 A、右栏却画着 B）
     */
    val openedLibraryId: String?
        get() = if (pane == PadPane.Source) sourceLibraryId else selectedId

    /** 打开一条库条目（列表 / 搜索结果 / 手机形态里点的）：来源态下记成来源那边的「已在库」那条 */
    fun open(id: String) {
        if (pane == PadPane.Source) {
            sourceLibraryId = id
            sourcePreviewId = null
        } else {
            selectedId = id
        }
        settingsOpen = false
    }

    /** 不再看这一条（手机上离开详情页 / 换范围后不在新列表里）：来源态下收掉来源那边的内容 */
    fun clearSelection() {
        if (pane == PadPane.Source) {
            sourceLibraryId = null
            sourcePreviewId = null
        } else {
            selectedId = null
        }
    }

    fun openSidebar() {
        if (pane == PadPane.Sidebar) return
        sidebarFrom = pane
        pane = PadPane.Sidebar
    }

    fun closeSidebar() {
        pane = when {
            sidebarFrom == PadPane.Source && sourceId != null -> PadPane.Source
            sidebarFrom == PadPane.Wiki -> PadPane.Wiki
            else -> PadPane.Library
        }
    }

    /** 进 Wiki 页列表：右栏是上次看的那一页（没有就是空态） */
    fun showWiki() {
        pane = PadPane.Wiki
        settingsOpen = false
    }

    fun showSearch() {
        pane = PadPane.Search
        settingsOpen = false
    }

    /** 回到库列表（侧栏里点了目录 / 标签 / 状态 / 库范围行，或返回键）：右栏里来源那边的内容收掉 */
    fun showLibrary() {
        pane = PadPane.Library
        sourceLibraryId = null
        sourcePreviewId = null
        settingsOpen = false
    }

    /** 进某个来源的条目列表：右栏从空态开始 */
    fun showSource(id: String) {
        pane = PadPane.Source
        sourceId = id
        sourceLibraryId = null
        sourcePreviewId = null
        settingsOpen = false
    }

    /** 断开连接 = 离开了资料库：全部回到初始 */
    fun reset() {
        selectedId = null
        pane = PadPane.Library
        sidebarFrom = PadPane.Library
        sourceId = null
        sourceLibraryId = null
        sourcePreviewId = null
        settingsOpen = false
        wikiSlug = null
    }

    companion object {
        /**
         * 存成一列（字符串 / 布尔）；空串 = null。saveable 的类型写死 Any——不然它会从 listOf 推出
         * String 与 Boolean 的公共超类型，restore 那头就没法当 String 用。
         */
        val Saver: Saver<PadState, Any> = listSaver(
            save = { s ->
                listOf<Any>(
                    s.selectedId.orEmpty(),
                    s.pane.name,
                    s.sidebarFrom.name,
                    s.sourceId.orEmpty(),
                    s.sourceLibraryId.orEmpty(),
                    s.sourcePreviewId.orEmpty(),
                    s.settingsOpen,
                    s.wikiSlug.orEmpty(),
                )
            },
            restore = { values ->
                fun text(index: Int): String? = (values[index] as? String)?.ifEmpty { null }
                fun paneAt(index: Int): PadPane = (values[index] as? String)?.let { runCatching { PadPane.valueOf(it) }.getOrNull() }
                    ?: PadPane.Library

                PadState().apply {
                    selectedId = text(0)
                    pane = paneAt(1)
                    sidebarFrom = paneAt(2).takeIf { it == PadPane.Source || it == PadPane.Wiki } ?: PadPane.Library
                    sourceId = text(3)
                    sourceLibraryId = text(4)
                    sourcePreviewId = text(5)
                    settingsOpen = values[6] == true
                    wikiSlug = values.getOrNull(7)?.let { (it as? String)?.ifEmpty { null } }
                }
            },
        )
    }
}
