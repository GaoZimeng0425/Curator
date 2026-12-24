package dev.curator.reader.ui.library

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.MenuBook
import androidx.compose.material.icons.filled.Article
import androidx.compose.material.icons.filled.AutoStories
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material.icons.filled.Menu
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.ExpandLess
import androidx.compose.material.icons.filled.ExpandMore
import androidx.compose.material.icons.filled.Folder
import androidx.compose.material.icons.filled.Inventory2
import androidx.compose.material.icons.filled.MoveToInbox
import androidx.compose.material.icons.filled.PersonalVideo
import androidx.compose.material.icons.filled.Public
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material.icons.filled.Star
import androidx.compose.material.icons.filled.Tag
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DismissibleNavigationDrawer
import androidx.compose.material3.DrawerValue
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.ModalDrawerSheet
import androidx.compose.material3.Text
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.material3.rememberDrawerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.curator.reader.data.ItemSummary
import dev.curator.reader.data.ScopeEntry
import dev.curator.reader.data.TagCount
import dev.curator.reader.data.TreeNode
import dev.curator.reader.ui.AppViewModel
import dev.curator.reader.ui.BrowseFilter
import dev.curator.reader.ui.ListState
import dev.curator.reader.ui.SidebarState
import dev.curator.reader.ui.common.CardSurface
import dev.curator.reader.ui.common.EmptyState
import dev.curator.reader.ui.common.ErrorPane
import dev.curator.reader.ui.common.GhostButton
import dev.curator.reader.ui.common.HeaderIconButton
import dev.curator.reader.ui.common.ItemRow
import dev.curator.reader.ui.common.ScreenHeader
import dev.curator.reader.ui.common.fadingEdges
import dev.curator.reader.ui.common.timeBands
import dev.curator.reader.ui.statusTitleOf
import dev.curator.reader.ui.title
import dev.curator.reader.ui.theme.LocalReaderColors
import dev.curator.reader.ui.theme.ReaderColors
import kotlinx.coroutines.launch
import java.time.DayOfWeek
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.temporal.TemporalAdjusters

/**
 * 库浏览（FR2.1/FR4.1/FR4.2/FR4.3/FR5.2-5.4，Grok 风）——**手机形态**：遮罩抽屉里的侧栏（[SidebarContent]）
 * + 卡片分页列表（[LibraryList]：上下缘渐隐、时间分节吸顶 FR5.2、下拉刷新 FR5.3、首屏骨架 FR5.4，
 * 滚动到底自动加载下一页 FR1.3 分页口径）。过滤态在标题可见并可一键清除（FR4.3）。
 * 修订 14：抽屉的「B 站」「Dia」两行不再是库过滤，点进来源列表页（onOpenSource，ui/source）。
 * 修订 15：pad 双栏不进这里——左栏是 ui/pad 的 PadLibraryPane（同一个 [LibraryList]，侧栏收在 ☰ 里原地切换）。
 */
@Composable
fun LibraryScreen(
    vm: AppViewModel,
    onOpenItem: (String) -> Unit,
    onOpenSearch: () -> Unit,
    onChangeConnection: () -> Unit,
    onOpenSettings: () -> Unit,
    onOpenSource: (String) -> Unit = {},
    onOpenWiki: () -> Unit = {},
) {
    val colors = LocalReaderColors.current
    val drawerState = rememberDrawerState(DrawerValue.Closed)
    val scope = rememberCoroutineScope()

    DismissibleNavigationDrawer(
        drawerState = drawerState,
        drawerContent = {
            ModalDrawerSheet(drawerContainerColor = colors.Sheet) {
                // 抽屉单滚动列，与 Mac 侧栏同构（修订 13）：scopes 行 → 目录 → 标签 → 状态（手机特有）→ 设置；
                // 前三段的结构由 GET /api/v1/sidebar 给，端侧不写死
                SidebarContent(
                    state = vm.sidebarState,
                    filter = vm.filter,
                    onScope = { action ->
                        when (action) {
                            ScopeAction.All -> vm.selectDirectory(null)
                            ScopeAction.Inbox -> vm.selectDirectory("_inbox")
                            ScopeAction.Starred -> vm.selectStarred()
                            // 2026-12-02：「微信文章」= 库目录「微信文章」的过滤（公众号文章收录时直接进这里），同 Mac 侧栏顶部那一排
                            ScopeAction.Weixin -> vm.selectDirectory(WEIXIN_DIRECTORY)
                            // 修订 14：来源行进来源列表页（读 Mac 上保存下来的清单，只读），不再是库过滤
                            is ScopeAction.Source -> onOpenSource(action.raw)
                            ScopeAction.Wiki -> onOpenWiki()
                        }
                        scope.launch { drawerState.close() }
                    },
                    onSelectDirectory = { dir ->
                        vm.selectDirectory(dir)
                        scope.launch { drawerState.close() }
                    },
                    onTag = { tag ->
                        vm.selectTag(tag)
                        scope.launch { drawerState.close() }
                    },
                    onStatus = { raw ->
                        vm.selectStatus(raw)
                        scope.launch { drawerState.close() }
                    },
                    onOpenSettings = {
                        onOpenSettings()
                        scope.launch { drawerState.close() }
                    },
                    onRetrySidebar = vm::loadSidebar,
                )
            }
        },
    ) {
        Column(modifier = Modifier.fillMaxSize()) {
            ScreenHeader(
                title = vm.filter.title,
                // 顶栏按钮（2026-12-01 用户：「顶部样式不好看, 根本看不出来能点击, icon 也不对」）：圆底图标按钮
                leading = {
                    HeaderIconButton(Icons.Filled.Menu, contentDescription = "显示侧栏", onClick = { scope.launch { drawerState.open() } })
                },
                trailing = {
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        // 清除过滤（FR4.3）：过滤态才显示——回「全部」
                        if (vm.filter !is BrowseFilter.Directory) {
                            HeaderIconButton(Icons.Filled.Close, contentDescription = "清除过滤", onClick = vm::clearFilter)
                        }
                        HeaderIconButton(Icons.Filled.Search, contentDescription = "搜索", onClick = onOpenSearch)
                    }
                },
            )
            Box(modifier = Modifier.weight(1f)) {
                LibraryList(vm = vm, onOpenItem = onOpenItem, onChangeConnection = onChangeConnection)
            }
        }
    }
}

/**
 * 侧栏内容（修订 13：与 Mac 侧栏同构；修订 15 抽成共用）：手机抽屉与 pad 侧栏是**同一个组件**——
 * scopes 行 → 目录组 → 标签组 → 状态组（手机特有，恒在最后一段）→（可选）设置行。
 * 前三段的结构由 GET /api/v1/sidebar 给，端侧不写死。
 *
 * @param settingsRow 「⚙ 设置」行是否作为列表的最后一项：手机抽屉 = 是；pad 侧栏 = 否（钉在侧栏底部，见 PadSidebarPane）
 * @param settingsSelected 设置行的高亮态（pad 侧栏：右栏正显示设置时）
 * @param activeSourceId pad 侧栏此刻左栏正列着哪个来源的条目——对应的那一行高亮（手机上进来源页时抽屉已不可见，传 null）
 */
@Composable
internal fun SidebarContent(
    state: SidebarState,
    filter: BrowseFilter,
    onScope: (ScopeAction) -> Unit,
    onSelectDirectory: (String?) -> Unit,
    onTag: (String) -> Unit,
    onStatus: (String) -> Unit,
    onOpenSettings: () -> Unit,
    settingsRow: Boolean = true,
    settingsSelected: Boolean = false,
    activeSourceId: String? = null,
    activeWiki: Boolean = false,
    onRetrySidebar: () -> Unit = {},
) {
    LazyColumn(Modifier.fadingEdges(top = 12.dp)) {
        item(key = "drawer-top") { Spacer(Modifier.height(12.dp)) }
        sidebarSections(
            state = state,
            filter = filter,
            onScope = onScope,
            onSelectDirectory = onSelectDirectory,
            onTag = onTag,
            activeSourceId = activeSourceId,
            activeWiki = activeWiki,
            onRetry = onRetrySidebar,
        )
        // 正在看来源 / Wiki 时，库的那些行（目录 / 标签 / 状态）一行都不亮——同一时刻只亮正在看的那一个（2026-12-01）
        statusSection(filter = filter.takeIf { activeSourceId == null && !activeWiki }, onStatus = onStatus)
        // 「⚙ 设置」行：手机抽屉里是列表的最后一项；pad 侧栏里钉在侧栏底部（不在这里）
        if (settingsRow) {
            item(key = "drawer-settings") {
                Spacer(Modifier.height(16.dp))
                DrawerRow(
                    label = "设置",
                    selected = settingsSelected,
                    leading = { Icon(Icons.Filled.Settings, contentDescription = null, tint = LocalReaderColors.current.T2, modifier = Modifier.width(20.dp)) },
                    onClick = onOpenSettings,
                )
            }
        }
    }
}

/**
 * 库列表区（修订 15 抽成共用）：骨架 / 失败态 / 下拉刷新 + 分页卡片列表。
 * selectedId = pad 双栏当前打开的那一条（列表里抬升）；手机上不传。
 */
@Composable
internal fun LibraryList(
    vm: AppViewModel,
    onOpenItem: (String) -> Unit,
    onChangeConnection: () -> Unit,
    selectedId: String? = null,
) {
    Box(modifier = Modifier.fillMaxSize()) {
        when (val state = vm.listState) {
            is ListState.Loading -> SkeletonList()
            is ListState.Failed -> ErrorPane(
                error = state.error,
                onRetry = vm::retryList,
                onChangeConnection = onChangeConnection,
            )
            is ListState.Ready -> PullToRefreshBox(
                isRefreshing = vm.refreshing,
                onRefresh = vm::refresh,
                modifier = Modifier.fillMaxSize(),
            ) {
                PaginatedList(
                    state = state,
                    vm = vm,
                    onOpenItem = onOpenItem,
                    selectedId = selectedId,
                )
            }
        }
    }
}

@OptIn(ExperimentalFoundationApi::class, ExperimentalMaterial3Api::class)
@Composable
private fun PaginatedList(
    state: ListState.Ready,
    vm: AppViewModel,
    onOpenItem: (String) -> Unit,
    selectedId: String? = null,
) {
    val colors = LocalReaderColors.current
    val listState = rememberLazyListState()
    // 滚动接近尾部（最后 8 项内）即请求下一页——分页口径由服务端 meta 驱动
    val shouldLoadMore by remember {
        derivedStateOf {
            val last = listState.layoutInfo.visibleItemsInfo.lastOrNull()?.index ?: 0
            val total = listState.layoutInfo.totalItemsCount
            total > 0 && last >= total - 8
        }
    }
    LaunchedEffect(shouldLoadMore, state.page, state.totalPages) {
        if (shouldLoadMore) vm.loadNextPage()
    }

    LazyColumn(
        state = listState,
        modifier = Modifier.fillMaxSize().fadingEdges(),
        contentPadding = androidx.compose.foundation.layout.PaddingValues(bottom = 24.dp),
    ) {
        if (state.items.isEmpty()) {
            item {
                Box(Modifier.fillMaxWidth().padding(vertical = 48.dp), contentAlignment = Alignment.Center) {
                    EmptyState(if (vm.filter is BrowseFilter.Directory) "这里还没有条目" else "该维度下暂无条目")
                }
            }
        } else {
            // 时间分节吸顶（FR5.2）：与 Mac 同一套分节（今天 / 昨天 / 过去 7 天 / 过去 30 天 / 按月 / 按年），节标题随滚动吸顶
            val sections = timeBands(state.items, { it.created }).map { (band, bandItems) -> band.title to bandItems }
            sections.forEachIndexed { sectionIndex, (label, sectionItems) ->
                stickyHeader(key = "section-$label") {
                    // v1.2 修订 2：首节头顶距收紧 6dp（与顶栏标题贴近），后续节头维持 14dp
                    TimeSectionHeader(label, first = sectionIndex == 0)
                }
                items(sectionItems, key = { it.id }) { item ->
                    ItemRow(
                        item = item,
                        connection = vm.connection,
                        onClick = { onOpenItem(item.id) },
                        selected = item.id == selectedId,
                    )
                }
            }
            if (state.loadingMore) {
                item {
                    Box(Modifier.fillMaxWidth().padding(12.dp), contentAlignment = Alignment.Center) {
                        CircularProgressIndicator(color = colors.Tint, modifier = Modifier.padding(4.dp).width(22.dp))
                    }
                }
            }
        }
    }
}

// MARK: 时间分节（FR5.2；2026-12-01 起与 Mac 同口径，见 ui/common/TimeLabels.kt）

/** 节标题（11sp T3，层级语言对齐 ScreenHeader 之下的微标注）；吸顶需不透明底防透叠 */
@Composable
private fun TimeSectionHeader(label: String, first: Boolean) {
    val colors = LocalReaderColors.current
    Text(
        label,
        fontSize = 11.sp,
        color = colors.T3,
        modifier = Modifier
            .fillMaxWidth()
            .background(colors.Bg)
            .padding(top = if (first) 6.dp else 14.dp, bottom = 8.dp)
            .padding(horizontal = 20.dp),
    )
}

// MARK: 首屏骨架（FR5.4：4 行 Surf 色卡片占位替代转圈；翻页 loading 保持转圈）

/** 首屏加载骨架：CardSurface 壳 + Surf2 色块，无 shimmer（Grok 静态克制风）。
 *  修订 14 起 internal：来源列表页（ui/source）的首屏骨架复用这一个，不另画。 */
@Composable
internal fun SkeletonList() {
    Column(modifier = Modifier.fillMaxSize().fadingEdges()) {
        repeat(6) { SkeletonRow() }
    }
}

/** 骨架行与索引行同形（2026-12-01，同 Mac）：左时间列｜标题 · 摘要 · 目录｜右缩略图 */
@Composable
private fun SkeletonRow() {
    val colors = LocalReaderColors.current
    Row(
        modifier = Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 12.dp),
        verticalAlignment = Alignment.Top,
    ) {
        Box(Modifier.padding(top = 2.dp, end = 12.dp).width(40.dp).height(10.dp).clip(RoundedCornerShape(3.dp)).background(colors.Surf2))
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Box(Modifier.fillMaxWidth(0.7f).height(14.dp).clip(RoundedCornerShape(4.dp)).background(colors.Surf2))
            Box(Modifier.fillMaxWidth(0.9f).height(11.dp).clip(RoundedCornerShape(4.dp)).background(colors.Surf2))
            Box(Modifier.fillMaxWidth(0.35f).height(9.dp).clip(RoundedCornerShape(3.dp)).background(colors.Surf2))
        }
        Spacer(Modifier.width(12.dp))
        Box(Modifier.width(64.dp).height(40.dp).clip(RoundedCornerShape(6.dp)).background(colors.Surf2))
    }
}

// MARK: 抽屉侧栏段（修订 13：与 Mac 侧栏同构——scopes 行 → 目录组 → 标签组；结构由 GET /api/v1/sidebar 给；
// Grok 风：无分割线，选中=Surf2 抬升底）

/** scopes 行 id → 端侧分派（契约取值：all / starred / inbox / wiki / source:<raw> / weixin）；不认识的 id 为 null = 不渲染 */
internal sealed interface ScopeAction {
    data object All : ScopeAction
    data object Starred : ScopeAction
    data object Inbox : ScopeAction
    /** 来源行：raw = 来源 id（如 bilibili / dia）——修订 14 起是进来源列表页的入参，不再过滤库列表 */
    data class Source(val raw: String) : ScopeAction
    /** Wiki（2026-12-01：Mac 能看的手机也要能看）：进 Wiki 页列表，不是库过滤 */
    data object Wiki : ScopeAction
    /** 微信文章（2026-12-02）：库目录 [WEIXIN_DIRECTORY] 的过滤，做法同「待整理」；Mac 侧栏把它钉在顶部一排 */
    data object Weixin : ScopeAction
}

/** 公众号文章所在的库目录（与 Mac 端 CaptureRouting.weixinArticleDirectory 同名） */
internal const val WEIXIN_DIRECTORY = "微信文章"

/** 一行 scopes 的渲染输入：接口给的行 + 端侧分派出的点击目标 */
private data class ScopeItem(val entry: ScopeEntry, val action: ScopeAction)

private fun scopeActionOf(id: String): ScopeAction? = when {
    id == "all" -> ScopeAction.All
    id == "starred" -> ScopeAction.Starred
    id == "inbox" -> ScopeAction.Inbox
    id == "wiki" -> ScopeAction.Wiki
    id == "weixin" -> ScopeAction.Weixin
    // source:<raw>：raw 即来源 id；前缀后为空视为不认识
    id.startsWith("source:") -> id.removePrefix("source:").takeIf { it.isNotEmpty() }?.let { ScopeAction.Source(it) }
    else -> null
}

/** scopes 行选中态：当前过滤维度与该行的点击目标相同即高亮。
 *  来源行：pad 侧栏里左栏正列着那个来源的条目时高亮（activeSourceId，修订 15）；
 *  手机上进来源列表页时抽屉已不可见，恒不高亮 */
private fun isScopeSelected(filter: BrowseFilter?, action: ScopeAction, activeSourceId: String?, activeWiki: Boolean): Boolean = when (action) {
    ScopeAction.All -> filter is BrowseFilter.Directory && filter.dir == null
    ScopeAction.Inbox -> filter is BrowseFilter.Directory && filter.dir == "_inbox"
    ScopeAction.Starred -> filter is BrowseFilter.Starred
    ScopeAction.Weixin -> filter is BrowseFilter.Directory && filter.dir == WEIXIN_DIRECTORY
    is ScopeAction.Source -> action.raw == activeSourceId
    ScopeAction.Wiki -> activeWiki
}

/** scopes 行图标：Dia 与将来新接的来源都用通用站点图标，图标色统一 T2（调用处） */
private fun scopeIconOf(action: ScopeAction): ImageVector = when (action) {
    ScopeAction.All -> Icons.Filled.Inventory2
    ScopeAction.Starred -> Icons.Filled.Star
    ScopeAction.Inbox -> Icons.Filled.MoveToInbox
    ScopeAction.Wiki -> Icons.Filled.AutoStories
    ScopeAction.Weixin -> Icons.Filled.Article
    is ScopeAction.Source -> when (action.raw) {
        "bilibili" -> Icons.Filled.PersonalVideo
        else -> Icons.Filled.Public
    }
}

/**
 * 接口驱动的三段：scopes 行（无分组标题）→ 目录组 → 标签组。未就绪（转圈/失败）时三段整体收成一行
 * 提示（沿用目录树的处理方式）；就绪后组与标题恒在（0 条也不消失），只列内容。
 */
private fun LazyListScope.sidebarSections(
    state: SidebarState,
    filter: BrowseFilter,
    onScope: (ScopeAction) -> Unit,
    onSelectDirectory: (String?) -> Unit,
    onTag: (String) -> Unit,
    activeSourceId: String? = null,
    activeWiki: Boolean = false,
    onRetry: () -> Unit = {},
) {
    when (state) {
        is SidebarState.Loading -> item(key = "sidebar-loading") {
            val colors = LocalReaderColors.current
            Box(Modifier.fillMaxWidth().padding(24.dp), contentAlignment = Alignment.Center) {
                CircularProgressIndicator(color = colors.Tint)
            }
        }
        is SidebarState.Failed -> item(key = "sidebar-failed") {
            val colors = LocalReaderColors.current
            // 断连的地方都要能点重试（2026-12-01 用户）：原因 + 「重试」
            Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Text(state.error.message ?: "侧栏加载失败", fontSize = 13.sp, color = colors.Err)
                GhostButton(text = "重试", onClick = onRetry)
            }
        }
        is SidebarState.Ready -> {
            val sidebar = state.sidebar
            // 同一时刻只亮正在看的那一个（2026-12-01 用户：「"全部"和"B 站"不共享 active 状态吗?」）：
            // 正在看来源 / Wiki 时，库的筛选（全部 / 目录 / 标签）虽然还记着，但侧栏上不亮
            val libraryFilter = filter.takeIf { activeSourceId == null && !activeWiki }
            // 不认识的 id（Mac 将来新加的行）直接滤掉：不渲染这一行，也不崩
            val scopes = sidebar.scopes.mapNotNull { entry ->
                scopeActionOf(entry.id)?.let { ScopeItem(entry, it) }
            }
            items(scopes, key = { "scope-${it.entry.id}" }) { scopeItem ->
                ScopeRow(
                    scopeItem = scopeItem,
                    selected = isScopeSelected(libraryFilter, scopeItem.action, activeSourceId, activeWiki),
                    onClick = { onScope(scopeItem.action) },
                )
            }
            item(key = "dir-title") {
                DrawerSectionTitle(sidebar.directories.title)
            }
            items(sidebar.directories.items, key = { "dir-${it.path}" }) { node ->
                TreeNodeRow(node = node, depth = 0, currentDir = (libraryFilter as? BrowseFilter.Directory)?.dir, onSelect = onSelectDirectory)
            }
            item(key = "tags-title") {
                DrawerSectionTitle(sidebar.tags.title)
            }
            tagsSection(tags = sidebar.tags.items, filter = libraryFilter, onTag = onTag)
        }
    }
}

/** scopes 行（全部 / 星标 / 待整理 / 来源）：标题与顺序照接口；计数 > 0 才显示（与 Mac 侧栏徽标 0 自动隐藏一致） */
@Composable
private fun ScopeRow(scopeItem: ScopeItem, selected: Boolean, onClick: () -> Unit) {
    DrawerRow(
        label = scopeItem.entry.title,
        selected = selected,
        leading = { Icon(scopeIconOf(scopeItem.action), contentDescription = null, tint = LocalReaderColors.current.T2, modifier = Modifier.width(20.dp)) },
        trailing = if (scopeItem.entry.count > 0) {
            { Text("${scopeItem.entry.count}", fontSize = 11.sp, color = LocalReaderColors.current.T3) }
        } else {
            null
        },
        onClick = onClick,
    )
}

/** 标签组内容（数据来自 sidebar.tags）：直接展开列出、不折叠（没有现成的折叠标准件，不新造）；0 条留一行占位 */
private fun LazyListScope.tagsSection(tags: List<TagCount>, filter: BrowseFilter?, onTag: (String) -> Unit) {
    if (tags.isEmpty()) {
        item(key = "tags-empty") {
            Text(
                "暂无标签",
                fontSize = 11.sp,
                color = LocalReaderColors.current.T3,
                modifier = Modifier.padding(horizontal = 28.dp, vertical = 8.dp),
            )
        }
    } else {
        items(tags, key = { "tag-${it.tag}" }) { tagCount ->
            TagRow(tagCount = tagCount, selected = filter is BrowseFilter.Tag && filter.tag == tagCount.tag, onClick = { onTag(tagCount.tag) })
        }
    }
}

// MARK: 抽屉状态组（FR4.2 状态四段；手机特有，Mac 侧栏没有——恒在最后一段）

/** 状态四段小点色（总规矩 5：状态色只出现在 ≤7dp 小点上）；LED 四色对齐线稿帧5 */
private fun statusDotColor(colors: ReaderColors, raw: String): Color = when (raw) {
    "wants" -> colors.LedWants
    "tried" -> colors.LedTried
    "using" -> colors.LedUsing
    else -> colors.LedAbandoned
}

private val drawerStatuses = listOf("wants", "tried", "using", "abandoned")

private fun LazyListScope.statusSection(filter: BrowseFilter?, onStatus: (String) -> Unit) {
    item(key = "status-title") {
        DrawerSectionTitle("状态")
    }
    items(drawerStatuses, key = { "status-$it" }) { raw ->
        val colors = LocalReaderColors.current
        DrawerRow(
            label = statusTitleOf(raw),
            selected = filter is BrowseFilter.Status && filter.raw == raw,
            leading = {
                Box(Modifier.width(20.dp), contentAlignment = Alignment.Center) {
                    Box(Modifier.size(7.dp).background(statusDotColor(colors, raw), RoundedCornerShape(50)))
                }
            },
            onClick = { onStatus(raw) },
        )
    }
}

/** 标签行（FR4.2）：#名 + 计数（T3 微标注），数据来自 GET /api/v1/sidebar 的 tags 组 */
@Composable
private fun TagRow(tagCount: TagCount, selected: Boolean, onClick: () -> Unit) {
    DrawerRow(
        label = "#${tagCount.tag}",
        selected = selected,
        leading = { Icon(Icons.Filled.Tag, contentDescription = null, tint = LocalReaderColors.current.T2, modifier = Modifier.width(20.dp)) },
        trailing = {
            Text("${tagCount.count}", fontSize = 11.sp, color = LocalReaderColors.current.T3)
        },
        onClick = onClick,
    )
}

/** 抽屉分组标题（总规矩 2：节标题 11sp T3）；左缘 24dp 与行图标左缘对齐（原型 .browse-head 口径） */
@Composable
private fun DrawerSectionTitle(text: String) {
    Text(
        text,
        fontSize = 11.sp,
        color = LocalReaderColors.current.T3,
        modifier = Modifier.padding(start = 24.dp, top = 20.dp, end = 12.dp, bottom = 8.dp),
    )
}

/** 侧栏行（抽屉与 pad 侧栏共用）：图标 + 标题 +（可选）计数；选中 = Surf2 抬升底 + SemiBold；depth = 目录层级缩进 */
@Composable
internal fun DrawerRow(
    label: String,
    selected: Boolean,
    onClick: () -> Unit,
    leading: (@Composable () -> Unit)? = null,
    depth: Int = 0,
    trailing: (@Composable () -> Unit)? = null,
) {
    val colors = LocalReaderColors.current
    // 交互态裁形（总规矩 7）：clip 先于 background/clickable
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 8.dp, vertical = 2.dp)
            .clip(RoundedCornerShape(12.dp))
            .background(if (selected) colors.Surf2 else Color.Transparent)
            .clickable(onClick = onClick)
            .padding(start = (8 + depth * 12).dp, end = 8.dp)
            .let { it.padding(horizontal = 8.dp, vertical = 10.dp) },
        verticalAlignment = Alignment.CenterVertically,
    ) {
        leading?.invoke()
        if (leading != null) Spacer(Modifier.width(10.dp))
        Text(
            label,
            fontSize = 14.sp,
            fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium,
            color = if (selected) colors.T1 else colors.T2,
            modifier = Modifier.weight(1f),
        )
        trailing?.invoke()
    }
}

@Composable
private fun TreeNodeRow(
    node: TreeNode,
    depth: Int,
    currentDir: String?,
    onSelect: (String?) -> Unit,
) {
    val colors = LocalReaderColors.current
    var expanded by remember(node.path) { mutableStateOf(false) }
    Column {
        DrawerRow(
            label = "${node.name}（${node.count}）",
            selected = currentDir == node.path,
            depth = depth,
            leading = {
                Icon(Icons.Filled.Folder, contentDescription = null, tint = colors.T2, modifier = Modifier.width(20.dp))
            },
            trailing = if (node.children.isNotEmpty()) {
                {
                    // v1.2 修订 1：箭头独立 clickable——仅展开/收起，不触发 onSelect；
                    // 嵌套 clickable 消费点击（clip 先于 clickable，总规矩 7）
                    Box(
                        contentAlignment = Alignment.Center,
                        modifier = Modifier
                            .clip(RoundedCornerShape(8.dp))
                            .clickable { expanded = !expanded }
                            .padding(6.dp),
                    ) {
                        Icon(
                            if (expanded) Icons.Filled.ExpandLess else Icons.Filled.ExpandMore,
                            contentDescription = if (expanded) "收起" else "展开",
                            tint = colors.T3,
                        )
                    }
                }
            } else {
                { Icon(Icons.Filled.ChevronRight, contentDescription = null, tint = Color.Transparent, modifier = Modifier.width(24.dp)) }
            },
            // v1.2 修订 1：行点击=进入目录（选中+关抽屉），不再顺带展开/收起
            onClick = { onSelect(node.path) },
        )
        if (expanded) {
            node.children.forEach { child ->
                TreeNodeRow(node = child, depth = depth + 1, currentDir = currentDir, onSelect = onSelect)
            }
        }
    }
}
