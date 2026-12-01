package dev.curator.reader.ui.pad

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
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
import androidx.compose.material.icons.automirrored.filled.ViewSidebar
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import dev.curator.reader.ui.common.HeaderIconButton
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
    /** 打开侧栏；null = 侧栏常驻（Pad 横屏三栏），顶栏不放侧栏按钮 */
    onOpenSidebar: (() -> Unit)?,
    onOpenSearch: () -> Unit,
    onOpenItem: (String) -> Unit,
    onChangeConnection: () -> Unit,
) {
    val colors = LocalReaderColors.current
    Column(modifier = Modifier.fillMaxSize()) {
        ScreenHeader(
            title = vm.filter.title,
            leading = onOpenSidebar?.let { open -> { SidebarToggleButton(onClick = open) } },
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
    /** 回到打开侧栏前的那一栏；null = 侧栏常驻（三栏），没有返回 */
    onBack: (() -> Unit)?,
    onScope: (ScopeAction) -> Unit,
    onSelectDirectory: (String?) -> Unit,
    onTag: (String) -> Unit,
    onStatus: (String) -> Unit,
    onToggleSettings: () -> Unit,
    activeWiki: Boolean = false,
) {
    val colors = LocalReaderColors.current
    Column(modifier = Modifier.fillMaxSize().background(colors.Sheet)) {
        // 顶栏：常驻时写「Curator」；原地换上时只有 ←（高度与别的顶栏一致）
        ScreenHeader(
            title = if (onBack == null) "Curator" else "",
            leading = onBack?.let { back -> {
                HeaderIconButton(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "返回", onClick = back)
            } },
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
                activeWiki = activeWiki,
                onRetrySidebar = vm::loadSidebar,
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

/** 打开侧栏的按钮（双栏、侧栏不常驻时）：与 Mac 的侧栏按钮同一个意思的图标，圆底一眼看得出能点 */
@Composable
internal fun SidebarToggleButton(onClick: () -> Unit) {
    HeaderIconButton(Icons.AutoMirrored.Filled.ViewSidebar, contentDescription = "显示侧栏", onClick = onClick)
}
