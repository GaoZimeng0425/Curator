package dev.curator.reader.ui.pad

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.width
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.filled.MenuBook
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import dev.curator.reader.ui.AppViewModel
import dev.curator.reader.ui.BrowseFilter
import dev.curator.reader.ui.library.DrawerRow
import dev.curator.reader.ui.library.LibraryList
import dev.curator.reader.ui.library.ScopeAction
import dev.curator.reader.ui.library.SidebarContent
import dev.curator.reader.ui.common.ScreenHeader
import dev.curator.reader.ui.theme.LocalReaderColors
import dev.curator.reader.ui.title

/**
 * pad 双栏的左栏里「库列表」与「侧栏」两种内容（修订 15，DESIGN-MOBILE「Pad 形态」）。
 * 另外两种——搜索、来源条目列表——直接用它们各自的屏（SearchScreen / SourceScreen），这里不重画。
 */

/**
 * 左栏 · 库列表：顶栏 `[☰][范围名][✕(过滤态)][🔍]` + 库列表。
 * 列表是手机那一份（[LibraryList]）；区别只在 ☰ 打开的是左栏自己的侧栏，以及 selectedId 那一行抬升
 * （右栏正打开着它）。
 */
@Composable
internal fun PadLibraryPane(
    vm: AppViewModel,
    selectedId: String?,
    onOpenSidebar: () -> Unit,
    onOpenSearch: () -> Unit,
    onOpenItem: (String) -> Unit,
    onChangeConnection: () -> Unit,
) {
    val colors = LocalReaderColors.current
    Column(modifier = Modifier.fillMaxSize()) {
        ScreenHeader(
            title = vm.filter.title,
            leading = {
                IconButton(onClick = onOpenSidebar) {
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
                    IconButton(onClick = onOpenSearch) {
                        Icon(Icons.Filled.Search, contentDescription = "搜索", tint = colors.T2)
                    }
                }
            },
        )
        Box(modifier = Modifier.weight(1f)) {
            LibraryList(vm = vm, onOpenItem = onOpenItem, onChangeConnection = onChangeConnection, selectedId = selectedId)
        }
    }
}

/**
 * 左栏 · 侧栏：顶栏 `[←]`（回到打开它之前的那一栏）+ 侧栏内容 + 钉在底部的「⚙ 设置」行。
 * 内容与手机抽屉是**同一个组件**（[SidebarContent]）；这里整栏铺抽屉的 Sheet 底。
 * 设置行钉在底部、不随内容滚动——800dp 高的窗口放不下整棵目录树，滚到底才找得到设置不行（手机抽屉不变）。
 */
@Composable
internal fun PadSidebarPane(
    vm: AppViewModel,
    activeSourceId: String?,
    settingsOpen: Boolean,
    onBack: () -> Unit,
    onScope: (ScopeAction) -> Unit,
    onSelectDirectory: (String?) -> Unit,
    onTag: (String) -> Unit,
    onStatus: (String) -> Unit,
    onToggleSettings: () -> Unit,
) {
    val colors = LocalReaderColors.current
    Column(modifier = Modifier.fillMaxSize().background(colors.Sheet)) {
        // 顶栏没有标题（侧栏不需要），只有 ←；高度与别的顶栏一致
        ScreenHeader(
            title = "",
            leading = {
                IconButton(onClick = onBack) {
                    Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "返回", tint = colors.T2)
                }
            },
        )
        Box(modifier = Modifier.weight(1f)) {
            SidebarContent(
                state = vm.sidebarState,
                filter = vm.filter,
                onScope = onScope,
                onSelectDirectory = onSelectDirectory,
                onTag = onTag,
                onStatus = onStatus,
                onOpenSettings = onToggleSettings,
                settingsRow = false,
                settingsSelected = settingsOpen,
                activeSourceId = activeSourceId,
            )
        }
        DrawerRow(
            label = "设置",
            selected = settingsOpen,
            leading = {
                Icon(Icons.Filled.Settings, contentDescription = null, tint = colors.T2, modifier = Modifier.width(20.dp))
            },
            onClick = onToggleSettings,
        )
    }
}
