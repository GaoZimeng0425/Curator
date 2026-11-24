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
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.ExpandLess
import androidx.compose.material.icons.filled.ExpandMore
import androidx.compose.material.icons.filled.Folder
import androidx.compose.material.icons.filled.Inbox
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
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.curator.reader.data.ItemSummary
import dev.curator.reader.data.TagCount
import dev.curator.reader.data.TreeNode
import dev.curator.reader.ui.AppViewModel
import dev.curator.reader.ui.BrowseFilter
import dev.curator.reader.ui.ListState
import dev.curator.reader.ui.TagsState
import dev.curator.reader.ui.TreeState
import dev.curator.reader.ui.common.CardSurface
import dev.curator.reader.ui.common.EmptyState
import dev.curator.reader.ui.common.ErrorPane
import dev.curator.reader.ui.common.ItemRow
import dev.curator.reader.ui.common.ScreenHeader
import dev.curator.reader.ui.common.fadingEdges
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
 * 库浏览（FR2.1/FR4.1/FR4.2/FR4.3/FR5.2-5.4/FR8.1，Grok 风）：目录树抽屉
 * （Sheet 底、无分割线）+「浏览」段（星标/状态四段/标签列表，FR4.2）+ 卡片分页列表
 * （上下缘渐隐、时间分节吸顶 FR5.2、下拉刷新 FR5.3、首屏骨架 FR5.4），
 * 滚动到底自动加载下一页（FR1.3 分页口径）。过滤态在标题可见并可一键清除（FR4.3）。
 * v1.2 修订 4：抽屉底部「⚙ 设置」行；pad 态左栏顶栏 ⚙ 入口（settingsInHeader）。
 */
@Composable
fun LibraryScreen(
    vm: AppViewModel,
    onOpenItem: (String) -> Unit,
    onOpenSearch: () -> Unit,
    onChangeConnection: () -> Unit,
    onOpenSettings: () -> Unit,
    settingsInHeader: Boolean = false,
) {
    val colors = LocalReaderColors.current
    val drawerState = rememberDrawerState(DrawerValue.Closed)
    val scope = rememberCoroutineScope()

    DismissibleNavigationDrawer(
        drawerState = drawerState,
        drawerContent = {
            ModalDrawerSheet(drawerContainerColor = colors.Sheet) {
                // 抽屉单滚动列：目录段 + 浏览段（FR4.2）——目录树下方加浏览维度
                LazyColumn(Modifier.fadingEdges(top = 12.dp)) {
                    item(key = "dir-title") {
                        DrawerSectionTitle("目录")
                    }
                    directorySection(
                        state = vm.treeState,
                        selectedDir = (vm.filter as? BrowseFilter.Directory)?.dir,
                        onSelect = { dir ->
                            vm.selectDirectory(dir)
                            scope.launch { drawerState.close() }
                        },
                    )
                    item(key = "browse-title") {
                        DrawerSectionTitle("浏览")
                    }
                    browseSection(
                        tagsState = vm.tagsState,
                        filter = vm.filter,
                        onStarred = {
                            vm.selectStarred()
                            scope.launch { drawerState.close() }
                        },
                        onStatus = { raw ->
                            vm.selectStatus(raw)
                            scope.launch { drawerState.close() }
                        },
                        onTag = { tag ->
                            vm.selectTag(tag)
                            scope.launch { drawerState.close() }
                        },
                        onRetryTags = vm::loadTags,
                    )
                    // v1.2 修订 4：抽屉底部「⚙ 设置」行（手机=NavHost 路由；pad=全屏 Dialog，由调用方分流）
                    item(key = "drawer-settings") {
                        Spacer(Modifier.height(16.dp))
                        DrawerRow(
                            label = "设置",
                            selected = false,
                            leading = { Icon(Icons.Filled.Settings, contentDescription = null, tint = colors.T2, modifier = Modifier.width(20.dp)) },
                            onClick = {
                                onOpenSettings()
                                scope.launch { drawerState.close() }
                            },
                        )
                    }
                }
            }
        },
    ) {
        Column(modifier = Modifier.fillMaxSize()) {
            ScreenHeader(
                title = vm.filter.title,
                leading = {
                    IconButton(onClick = { scope.launch { drawerState.open() } }) {
                        Icon(Icons.AutoMirrored.Filled.MenuBook, contentDescription = "目录", tint = colors.T2)
                    }
                },
                trailing = {
                    Row {
                        // 清除过滤（FR4.3）：过滤态才显示——回「全部」
                        if (vm.filter !is BrowseFilter.Directory) {
                            IconButton(onClick = vm::clearFilter) {
                                Icon(Icons.Filled.Close, contentDescription = "清除过滤", tint = colors.T2)
                            }
                        }
                        // v1.2 修订 4：pad 双栏无 NavHost——左栏顶栏 ⚙ 直开设置
                        if (settingsInHeader) {
                            IconButton(onClick = onOpenSettings) {
                                Icon(Icons.Filled.Settings, contentDescription = "设置", tint = colors.T2)
                            }
                        }
                        IconButton(onClick = onOpenSearch) {
                            Icon(Icons.Filled.Search, contentDescription = "搜索", tint = colors.T2)
                        }
                    }
                },
            )
            Box(modifier = Modifier.weight(1f)) {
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
                        )
                    }
                }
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
            // 时间分节吸顶（FR5.2）：今天/昨天/本周/更早，节标题随滚动吸顶
            val sections = groupByTimeSection(state.items)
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

// MARK: 时间分节（FR5.2，对齐 Mac 端口径：今天/昨天/本周/更早，本地时区自然日）

private val timeSectionOrder = listOf("今天", "昨天", "本周", "更早")

/** 按收藏时间分节（纯函数）：节序固定，节内保持服务端排序（created 降序）。 */
private fun groupByTimeSection(items: List<ItemSummary>): List<Pair<String, List<ItemSummary>>> {
    val today = LocalDate.now()
    val grouped = items.groupBy { sectionLabelOf(it.created, today) }
    return timeSectionOrder.mapNotNull { label -> grouped[label]?.let { label to it } }
}

private fun sectionLabelOf(epochSeconds: Long, today: LocalDate): String {
    val date = Instant.ofEpochSecond(epochSeconds).atZone(ZoneId.systemDefault()).toLocalDate()
    val weekStart = today.with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY))
    return when {
        !date.isBefore(today) -> "今天"
        date.isEqual(today.minusDays(1)) -> "昨天"
        !date.isBefore(weekStart) -> "本周"
        else -> "更早"
    }
}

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

/** 首屏加载骨架：CardSurface 壳 + Surf2 色块，无 shimmer（Grok 静态克制风）。 */
@Composable
private fun SkeletonList() {
    Column(
        modifier = Modifier.fillMaxSize().fadingEdges(),
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        repeat(4) { SkeletonRow() }
    }
}

@Composable
private fun SkeletonRow() {
    val colors = LocalReaderColors.current
    CardSurface(onClick = null) {
        Box(
            Modifier
                .size(48.dp)
                .clip(RoundedCornerShape(12.dp))
                .background(colors.Surf2),
        )
        Spacer(Modifier.width(13.dp))
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Box(
                Modifier
                    .fillMaxWidth(0.7f)
                    .height(14.dp)
                    .clip(RoundedCornerShape(4.dp))
                    .background(colors.Surf2),
            )
            Box(
                Modifier
                    .fillMaxWidth(0.45f)
                    .height(11.dp)
                    .clip(RoundedCornerShape(4.dp))
                    .background(colors.Surf2),
            )
        }
    }
}

// MARK: 抽屉目录段（可折叠；Grok 风：无分割线，选中=Surf2 抬升底）

private fun LazyListScope.directorySection(
    state: TreeState,
    selectedDir: String?,
    onSelect: (String?) -> Unit,
) {
    when (state) {
        is TreeState.Loading -> item(key = "dir-loading") {
            val colors = LocalReaderColors.current
            Box(Modifier.fillMaxWidth().padding(24.dp), contentAlignment = Alignment.Center) {
                CircularProgressIndicator(color = colors.Tint)
            }
        }
        is TreeState.Failed -> item(key = "dir-failed") {
            val colors = LocalReaderColors.current
            Column(Modifier.padding(16.dp)) {
                Text(state.error.message ?: "目录加载失败", fontSize = 13.sp, color = colors.Err)
            }
        }
        is TreeState.Ready -> {
            item(key = "dir-all") {
                DrawerRow(
                    label = "全部",
                    selected = selectedDir == null,
                    leading = { Icon(Icons.Filled.Inbox, contentDescription = null, tint = LocalReaderColors.current.T2, modifier = Modifier.width(20.dp)) },
                    onClick = { onSelect(null) },
                )
            }
            item(key = "dir-inbox") {
                DrawerRow(
                    label = "待整理（_inbox）",
                    selected = selectedDir == "_inbox",
                    leading = { Icon(Icons.Filled.Inbox, contentDescription = null, tint = LocalReaderColors.current.T2, modifier = Modifier.width(20.dp)) },
                    onClick = { onSelect("_inbox") },
                )
            }
            items(state.nodes, key = { it.path }) { node ->
                TreeNodeRow(node = node, depth = 0, currentDir = selectedDir, onSelect = onSelect)
            }
        }
    }
}

// MARK: 抽屉「浏览」段（FR4.2：星标 + 状态四段 + 标签列表）

/** 状态四段小点色（总规矩 5：状态色只出现在 ≤7dp 小点上）；LED 四色对齐线稿帧5 */
private fun statusDotColor(colors: ReaderColors, raw: String): Color = when (raw) {
    "wants" -> colors.LedWants
    "tried" -> colors.LedTried
    "using" -> colors.LedUsing
    else -> colors.LedAbandoned
}

private val browseStatuses = listOf("wants", "tried", "using", "abandoned")

private fun LazyListScope.browseSection(
    tagsState: TagsState,
    filter: BrowseFilter,
    onStarred: () -> Unit,
    onStatus: (String) -> Unit,
    onTag: (String) -> Unit,
    onRetryTags: () -> Unit,
) {
    item(key = "browse-starred") {
        DrawerRow(
            label = "★ 星标",
            selected = filter is BrowseFilter.Starred,
            leading = { Icon(Icons.Filled.Star, contentDescription = null, tint = LocalReaderColors.current.T2, modifier = Modifier.width(20.dp)) },
            onClick = onStarred,
        )
    }
    items(browseStatuses, key = { "browse-status-$it" }) { raw ->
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
    when (tagsState) {
        is TagsState.Loading -> item(key = "tags-loading") {
            val colors = LocalReaderColors.current
            Box(Modifier.fillMaxWidth().padding(vertical = 20.dp), contentAlignment = Alignment.Center) {
                CircularProgressIndicator(color = colors.Tint, modifier = Modifier.width(22.dp))
            }
        }
        is TagsState.Failed -> item(key = "tags-failed") {
            val colors = LocalReaderColors.current
            Column(
                Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Text("标签加载失败", fontSize = 12.sp, color = colors.T2)
                Text(
                    "重试",
                    fontSize = 12.sp,
                    color = colors.Tint,
                    modifier = Modifier
                        .clip(RoundedCornerShape(8.dp))
                        .clickable(onClick = onRetryTags)
                        .padding(horizontal = 12.dp, vertical = 6.dp),
                )
            }
        }
        is TagsState.Ready -> {
            if (tagsState.tags.isEmpty()) {
                item(key = "tags-empty") {
                    Text(
                        "暂无标签",
                        fontSize = 11.sp,
                        color = LocalReaderColors.current.T3,
                        modifier = Modifier.padding(horizontal = 28.dp, vertical = 8.dp),
                    )
                }
            } else {
                items(tagsState.tags, key = { "browse-tag-${it.tag}" }) { tagCount ->
                    TagRow(tagCount = tagCount, selected = filter is BrowseFilter.Tag && filter.tag == tagCount.tag, onClick = { onTag(tagCount.tag) })
                }
            }
        }
    }
}

/** 标签行（FR4.2）：#名 + 计数（T3 微标注），现读 tags 端点 */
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

@Composable
private fun DrawerSectionTitle(text: String) {
    Text(
        text,
        fontSize = 19.sp,
        fontWeight = FontWeight.SemiBold,
        modifier = Modifier.padding(horizontal = 20.dp, vertical = 12.dp),
    )
}

@Composable
private fun DrawerRow(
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
