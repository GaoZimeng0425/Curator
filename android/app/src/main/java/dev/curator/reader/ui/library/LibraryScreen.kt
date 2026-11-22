package dev.curator.reader.ui.library

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.MenuBook
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material.icons.filled.ExpandLess
import androidx.compose.material.icons.filled.ExpandMore
import androidx.compose.material.icons.filled.Folder
import androidx.compose.material.icons.filled.Inbox
import androidx.compose.material.icons.filled.Search
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DismissibleNavigationDrawer
import androidx.compose.material3.DrawerValue
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.ModalDrawerSheet
import androidx.compose.material3.Text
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
import dev.curator.reader.data.TreeNode
import dev.curator.reader.ui.AppViewModel
import dev.curator.reader.ui.ListState
import dev.curator.reader.ui.TreeState
import dev.curator.reader.ui.common.CardSurface
import dev.curator.reader.ui.common.EmptyState
import dev.curator.reader.ui.common.ErrorPane
import dev.curator.reader.ui.common.ItemRow
import dev.curator.reader.ui.common.ScreenHeader
import dev.curator.reader.ui.common.fadingEdges
import dev.curator.reader.ui.theme.C
import kotlinx.coroutines.launch

/**
 * 库浏览（FR2.1/FR4.1/FR8.1 手机单栏，Grok 风）：目录树抽屉（Sheet 底、无分割线）+
 * 卡片分页列表（上下缘渐隐），滚动到底自动加载下一页（FR1.3 分页口径）。
 */
@Composable
fun LibraryScreen(
    vm: AppViewModel,
    onOpenItem: (String) -> Unit,
    onOpenSearch: () -> Unit,
    onChangeConnection: () -> Unit,
) {
    val drawerState = rememberDrawerState(DrawerValue.Closed)
    val scope = rememberCoroutineScope()

    DismissibleNavigationDrawer(
        drawerState = drawerState,
        drawerContent = {
            ModalDrawerSheet(drawerContainerColor = C.Sheet) {
                Column(Modifier.padding(top = 12.dp)) {
                    Text(
                        "目录",
                        fontSize = 19.sp,
                        fontWeight = FontWeight.SemiBold,
                        modifier = Modifier.padding(horizontal = 20.dp, vertical = 12.dp),
                    )
                    DirectoryTree(
                        state = vm.treeState,
                        currentDir = vm.currentDir,
                        onSelect = { dir ->
                            vm.selectDirectory(dir)
                            scope.launch { drawerState.close() }
                        },
                    )
                }
            }
        },
    ) {
        Column(modifier = Modifier.fillMaxSize()) {
            ScreenHeader(
                title = vm.currentDir ?: "全部",
                leading = {
                    IconButton(onClick = { scope.launch { drawerState.open() } }) {
                        Icon(Icons.AutoMirrored.Filled.MenuBook, contentDescription = "目录", tint = C.T2)
                    }
                },
                trailing = {
                    IconButton(onClick = onOpenSearch) {
                        Icon(Icons.Filled.Search, contentDescription = "搜索", tint = C.T2)
                    }
                },
            )
            Box(modifier = Modifier.weight(1f)) {
                when (val state = vm.listState) {
                    is ListState.Loading -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                        CircularProgressIndicator(color = C.Tint)
                    }
                    is ListState.Failed -> ErrorPane(
                        error = state.error,
                        onRetry = vm::retryList,
                        onChangeConnection = onChangeConnection,
                    )
                    is ListState.Ready -> PaginatedList(
                        state = state,
                        vm = vm,
                        onOpenItem = onOpenItem,
                    )
                }
            }
        }
    }
}

@Composable
private fun PaginatedList(
    state: ListState.Ready,
    vm: AppViewModel,
    onOpenItem: (String) -> Unit,
) {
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
                    EmptyState("这里还没有条目")
                }
            }
        } else {
            items(state.items, key = { it.id }) { item ->
                ItemRow(
                    item = item,
                    connection = vm.connection,
                    onClick = { onOpenItem(item.id) },
                )
            }
            if (state.loadingMore) {
                item {
                    Box(Modifier.fillMaxWidth().padding(12.dp), contentAlignment = Alignment.Center) {
                        CircularProgressIndicator(color = C.Tint, modifier = Modifier.padding(4.dp).width(22.dp))
                    }
                }
            }
        }
    }
}

// MARK: 目录树（抽屉内，可折叠；Grok 风：无分割线，选中=Surf2 抬升底）

@Composable
private fun DirectoryTree(
    state: TreeState,
    currentDir: String?,
    onSelect: (String?) -> Unit,
) {
    when (state) {
        is TreeState.Loading -> Box(Modifier.fillMaxWidth().padding(24.dp), contentAlignment = Alignment.Center) {
            CircularProgressIndicator(color = C.Tint)
        }
        is TreeState.Failed -> Column(Modifier.padding(16.dp)) {
            Text(state.error.message ?: "目录加载失败", fontSize = 13.sp, color = C.Err)
        }
        is TreeState.Ready -> LazyColumn(Modifier.fadingEdges(top = 12.dp)) {
            item {
                DrawerRow(
                    label = "全部",
                    selected = currentDir == null,
                    leading = { Icon(Icons.Filled.Inbox, contentDescription = null, tint = C.T2, modifier = Modifier.width(20.dp)) },
                    onClick = { onSelect(null) },
                )
            }
            item {
                DrawerRow(
                    label = "待整理（_inbox）",
                    selected = currentDir == "_inbox",
                    leading = { Icon(Icons.Filled.Inbox, contentDescription = null, tint = C.T2, modifier = Modifier.width(20.dp)) },
                    onClick = { onSelect("_inbox") },
                )
            }
            items(state.nodes, key = { it.path }) { node ->
                TreeNodeRow(node = node, depth = 0, currentDir = currentDir, onSelect = onSelect)
            }
        }
    }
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
    // 交互态裁形（总规矩 7）：clip 先于 background/clickable
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 8.dp, vertical = 2.dp)
            .clip(RoundedCornerShape(12.dp))
            .background(if (selected) C.Surf2 else Color.Transparent)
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
            color = if (selected) C.T1 else C.T2,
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
    var expanded by remember(node.path) { mutableStateOf(false) }
    Column {
        DrawerRow(
            label = "${node.name}（${node.count}）",
            selected = currentDir == node.path,
            depth = depth,
            leading = {
                Icon(Icons.Filled.Folder, contentDescription = null, tint = C.T2, modifier = Modifier.width(20.dp))
            },
            trailing = if (node.children.isNotEmpty()) {
                {
                    Icon(
                        if (expanded) Icons.Filled.ExpandLess else Icons.Filled.ExpandMore,
                        contentDescription = if (expanded) "收起" else "展开",
                        tint = C.T3,
                    )
                }
            } else {
                { Icon(Icons.Filled.ChevronRight, contentDescription = null, tint = Color.Transparent, modifier = Modifier.width(24.dp)) }
            },
            onClick = {
                if (node.children.isNotEmpty()) expanded = !expanded
                onSelect(node.path)
            },
        )
        if (expanded) {
            node.children.forEach { child ->
                TreeNodeRow(node = child, depth = depth + 1, currentDir = currentDir, onSelect = onSelect)
            }
        }
    }
}
