package dev.curator.reader.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.width
import androidx.compose.material3.VerticalDivider
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.unit.dp
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.filled.MenuBook
import dev.curator.reader.ui.common.HeaderIconButton
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.adaptive.ExperimentalMaterial3AdaptiveApi
import androidx.compose.material3.adaptive.WindowAdaptiveInfo
import androidx.compose.material3.adaptive.currentWindowAdaptiveInfo
import androidx.compose.material3.adaptive.layout.AnimatedPane
import androidx.compose.material3.adaptive.layout.ListDetailPaneScaffold
import androidx.compose.material3.adaptive.navigation.rememberListDetailPaneScaffoldNavigator
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.lifecycle.compose.LifecycleResumeEffect
import androidx.lifecycle.viewmodel.compose.LocalViewModelStoreOwner
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.navigation.NavController
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.composable
import androidx.navigation.compose.rememberNavController
import dev.curator.reader.ui.connect.ConnectScreen
import dev.curator.reader.ui.detail.DetailPlaceholder
import dev.curator.reader.ui.detail.DetailScreen
import dev.curator.reader.ui.gallery.GalleryViewModel
import dev.curator.reader.ui.gallery.ImageViewer
import dev.curator.reader.ui.gallery.LocalGallery
import dev.curator.reader.ui.library.LibraryScreen
import dev.curator.reader.ui.library.ScopeAction
import dev.curator.reader.ui.library.WEIXIN_DIRECTORY
import dev.curator.reader.ui.pad.PadLayoutMode
import dev.curator.reader.ui.pad.PadLibraryPane
import dev.curator.reader.ui.pad.PadPane
import dev.curator.reader.ui.pad.PadSidebarPane
import dev.curator.reader.ui.pad.PadState
import dev.curator.reader.ui.pad.SIDEBAR_PANE_WIDTH_DP
import dev.curator.reader.ui.pad.SidebarToggleButton
import dev.curator.reader.ui.pad.showsSidebarPane
import dev.curator.reader.ui.wiki.WikiListScreen
import dev.curator.reader.ui.wiki.WikiPageScreen
import dev.curator.reader.ui.wiki.WikiViewModel
import dev.curator.reader.ui.pad.SelectionReconcile
import dev.curator.reader.ui.pad.padLayoutMode
import dev.curator.reader.ui.pad.paneScaffoldDirectiveFor
import dev.curator.reader.ui.pad.reconcileSelection
import dev.curator.reader.ui.search.SearchScreen
import dev.curator.reader.ui.settings.SettingsScreen
import dev.curator.reader.ui.source.SourceDetailScreen
import dev.curator.reader.ui.source.SourceScreen
import dev.curator.reader.ui.source.SourceViewModel
import dev.curator.reader.ui.source.openSource
import dev.curator.reader.ui.source.sourceRoutes
import dev.curator.reader.ui.theme.LocalReaderColors

/** Wiki 页列表 / 阅读页（手机主 NavHost，2026-12-01） */
private const val WIKI_ROUTE = "wiki"
private const val WIKI_PAGE_ROUTE = "wiki-page"

/**
 * 应用根（FR7.1/FR8.1）：无连接 → 连接屏；已连接 → 库浏览。
 * 布局按窗宽分流（修订 15，DESIGN-MOBILE「Pad 形态」；策略收 ui/pad/PadLayout.kt，只看窗口宽度不看设备型号）：
 * 不足 840dp 手机单栏 NavHost；840dp 起 pad 双栏（ListDetailPaneScaffold——左栏列表 / 搜索 / 来源 / 侧栏，
 * 右栏详情 / 设置 / 空态）。两种形态各自的界面状态记在 [PadState] 上，跨断点来回切不丢。
 */
@OptIn(ExperimentalMaterial3AdaptiveApi::class)
@Composable
fun ReaderApp() {
    val vm: AppViewModel = viewModel()
    val colors = LocalReaderColors.current
    val info = currentWindowAdaptiveInfo()
    val twoPane = padLayoutMode(info.windowSizeClass.minWidthDp) == PadLayoutMode.TwoPane
    // 回到前台：把失败的部分重取一次（2026-12-01：此前「再打开 App」仍停在「无法连接」）
    LifecycleResumeEffect(vm) {
        vm.retryFailed()
        onPauseOrDispose { }
    }

    // 安全距离单点：Bg 底铺满全屏（系统栏区域同色，视觉无缝），
    // 内容统一 safeDrawingPadding 退避状态栏/导航条/挖孔——修「没有安全距离」。
    Surface(Modifier.fillMaxSize(), color = colors.Bg) {
        val session = vm.session
        if (session == null) {
            Box(Modifier.fillMaxSize().safeDrawingPadding()) { ConnectScreen(vm) }
        } else {
            // 换了资料库就整棵重来：导航、选中、滚动位置、各页的 ViewModel 都不带过去
            key(session.id) {
                CompositionLocalProvider(LocalViewModelStoreOwner provides session) {
                    LibraryRoot(vm, info, twoPane)
                }
            }
        }
    }
}

/** 连着一个资料库时的全部界面。这里往下建的 ViewModel 都挂在 [LibrarySession] 上，断开或换连接时一起清掉 */
@OptIn(ExperimentalMaterial3AdaptiveApi::class)
@Composable
private fun LibraryRoot(vm: AppViewModel, info: WindowAdaptiveInfo, twoPane: Boolean) {
    val pad = rememberSaveable(saver = PadState.Saver) { PadState() }
    val gallery: GalleryViewModel = viewModel()
    CompositionLocalProvider(LocalGallery provides gallery) {
        // 大图开着时读屏软件只念大图页
        val covered = if (gallery.viewer.isOpen) Modifier.clearAndSetSemantics { } else Modifier
        Box(Modifier.fillMaxSize().safeDrawingPadding().then(covered)) {
            if (twoPane) PadRoot(vm, info, pad) else PhoneRoot(vm, pad)
        }
        // 写在最后：盖住整个窗口（含系统栏区域），返回键也先归它
        ImageViewer()
    }
}

/** 开关 Pad 右栏的设置；上次扫码没成功的原因不带进来 */
private fun toggleSettings(vm: AppViewModel, pad: PadState) {
    vm.clearConnectError()
    pad.settingsOpen = !pad.settingsOpen
}

// MARK: 手机单栏（FR8.1 首验形态）——修订 15 起只多了一件事：把「正在看的是哪一条」记到 pad.selectedId 上

@Composable
private fun PhoneRoot(vm: AppViewModel, pad: PadState) {
    val nav = rememberNavController()
    var confirmReset by remember { mutableStateOf(false) }
    val changeConnection = { confirmReset = true }

    // 点开一条库条目（库列表 / 搜索结果 / 来源里已在库的那条都走这里）：
    // 记到 pad.selectedId——拉宽成双栏时它就是右栏的选中项
    val openItem: (String) -> Unit = { id ->
        pad.open(id)
        vm.openItem(id)
        nav.navigate("detail")
    }

    NavHost(navController = nav, startDestination = "library") {
        composable("library") {
            LibraryScreen(
                vm = vm,
                onOpenItem = openItem,
                onOpenSearch = { nav.navigate("search") },
                onChangeConnection = changeConnection,
                onOpenSettings = {
                    // 上次扫码没成功的原因不带进来
                    vm.clearConnectError()
                    nav.navigate("settings")
                },
                // 修订 14：抽屉的「B 站」「Dia」→ 来源列表页（只读 Mac 上保存下来的清单；收藏在详情页一条条点）
                onOpenSource = { sourceId -> nav.openSource(sourceId) },
                // 2026-12-01：Wiki（Mac 能看的手机也要能看）
                onOpenWiki = { nav.navigate(WIKI_ROUTE) },
            )
        }
        composable(WIKI_ROUTE) {
            val wikiVm: WikiViewModel = viewModel(factory = WikiViewModel.factory(vm))
            WikiListScreen(
                vm = wikiVm,
                leading = { HeaderIconButton(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "返回", onClick = { nav.popBackStack() }) },
                onOpenPage = { slug ->
                    wikiVm.open(slug)
                    nav.navigate(WIKI_PAGE_ROUTE)
                },
                onChangeConnection = changeConnection,
            )
        }
        composable(WIKI_PAGE_ROUTE) {
            // 阅读页与列表页共用列表那一段持有的 VM
            val parent = remember { nav.getBackStackEntry(WIKI_ROUTE) }
            val wikiVm: WikiViewModel = viewModel(viewModelStoreOwner = parent, factory = WikiViewModel.factory(vm))
            WikiPageScreen(
                vm = wikiVm,
                onBack = { nav.popBackStack() },
                onOpenItem = openItem,
                onChangeConnection = changeConnection,
            )
        }
        composable("detail") {
            DetailScreen(
                vm = vm,
                onBack = { nav.popBackStack() },
                onChangeConnection = changeConnection,
            )
        }
        composable("search") {
            SearchScreen(
                vm = vm,
                onBack = { nav.popBackStack() },
                onOpenItem = openItem,
                onChangeConnection = changeConnection,
            )
        }
        composable("settings") {
            SettingsScreen(vm = vm, onBack = { nav.popBackStack() }, onDisconnect = changeConnection)
        }
        // 修订 14：来源列表页 + 来源条目详情页（ui/source）；已在库的条目直接开上面那个库详情
        sourceRoutes(
            nav = nav,
            appVm = vm,
            onChangeConnection = changeConnection,
            onOpenLibraryItem = openItem,
            onCloseList = { nav.popBackStack() },
        )
    }

    // 离开详情页 = 这一条不再「正在看」：顶栏的返回箭头、系统返回键都算——所以监听目的地的变化，
    // 而不是只挂在返回箭头的回调上。之后拉宽成双栏，右栏是空态，不是一条已经关掉的条目。
    // 写在 NavHost 之后：拉宽时整个手机形态离开组合，这个监听先于 NavHost 注销，不会被误触发。
    DisposableEffect(nav, pad) {
        // 注册的那一刻 NavController 会拿当前目的地立刻回调一次——那不是「离开详情页」，不能清
        var armed = false
        val listener = NavController.OnDestinationChangedListener { _, destination, _ ->
            if (armed && destination.route != "detail") pad.clearSelection()
        }
        nav.addOnDestinationChangedListener(listener)
        armed = true
        onDispose { nav.removeOnDestinationChangedListener(listener) }
    }

    // 从 pad 双栏缩窄过来（修订 15）：右栏正打开着的那一条直接进它的详情页，返回回到列表。
    // 冷启动、以及平时回到手机形态时都是没有选中，不导航——启动不自动打开任何条目。
    // 写在 NavHost 之后：导航图已经挂上才能 navigate。
    LaunchedEffect(Unit) {
        // 右栏开着的是哪一条：来源态下是「已在库」的那一条，否则是库的选中项
        val id = pad.openedLibraryId
        if (id != null) {
            vm.openItem(id)
            nav.navigate("detail") { launchSingleTop = true }
        } else if (nav.currentDestination?.route == "detail") {
            // 上次在手机上停在详情页就被拉宽、双栏里又没有了选中（比如换到一个空的范围）：回到列表
            nav.popBackStack(route = "library", inclusive = false)
        }
    }

    if (confirmReset) {
        ResetDialog(onConfirm = {
            confirmReset = false
            vm.resetConnection()
        }, onDismiss = { confirmReset = false })
    }
}

// MARK: pad 双栏（修订 15；窗宽 ≥840dp）——左栏列表，右栏详情 / 设置 / 空态

@OptIn(ExperimentalMaterial3AdaptiveApi::class)
@Composable
private fun PadRoot(vm: AppViewModel, info: WindowAdaptiveInfo, pad: PadState) {
    val colors = LocalReaderColors.current
    var confirmReset by remember { mutableStateOf(false) }
    val onChangeConnection = { confirmReset = true }
    // navigator 只用来拿 directive 与 scaffoldState：双栏常显，选中项不走路由（同 herdr-chat-bridge）
    val navigator = rememberListDetailPaneScaffoldNavigator(scaffoldDirective = paneScaffoldDirectiveFor(info))

    // 右栏的库详情始终对得上选中项：从手机形态带过来、或进程重建后详情已不在内存里时补取；没有选中就不留上一条。
    // 来源态右栏显示的是来源那边的内容，库的选中项不动。
    // 来源态下认「已在库」的那一条（pad.openedLibraryId），同样补取——此前来源态直接跳过，
    // 手机上又点开别的条目后拉宽，左栏记着 A、右栏画的却是 vm 里残留的 B。
    LaunchedEffect(pad.openedLibraryId, pad.pane) {
        val id = pad.openedLibraryId
        if (id != null) {
            if (vm.selectedId != id) vm.openItem(id)
        } else if (pad.pane != PadPane.Source) {
            // 来源态右栏没有库条目时显示的是来源预览 / 空态，不动库详情
            vm.closeDetail()
        }
    }

    // 换范围后选中项跟上列表（口径同 Mac 端 requirements §5.5 D2；判定是纯函数 reconcileSelection）。
    // 只管换范围：启动时不自动选中，同一范围内的下拉刷新 / 重试 / 翻页都不动。
    var handledScope by remember { mutableStateOf<BrowseFilter?>(null) }
    LaunchedEffect(vm.filter, vm.listState) {
        val ready = vm.listState as? ListState.Ready ?: return@LaunchedEffect
        if (ready.page != 1) return@LaunchedEffect
        val scope = vm.filter
        if (handledScope == null) {
            handledScope = scope
            return@LaunchedEffect
        }
        if (scope == handledScope) return@LaunchedEffect
        handledScope = scope
        when (reconcileSelection(pad.selectedId, ready.items.map { it.id })) {
            SelectionReconcile.Keep -> Unit
            SelectionReconcile.Clear -> {
                pad.clearSelection()
                vm.closeDetail()
            }
        }
    }

    // 来源态必须有来源 id（保存下来的状态不完整时回库列表，不渲染一个没有来源的来源列表）
    LaunchedEffect(pad.pane, pad.sourceId) {
        if (pad.pane == PadPane.Source && pad.sourceId == null) pad.showLibrary()
    }

    // 侧栏常驻（2026-12-01 用户：「不应该只有点击顶部才能出现分类」）：Pad 横屏三栏，与 Mac 同骨架；
    // 更窄的双栏（Pad 竖屏）侧栏仍收在左栏顶部的按钮里
    val sidebarPinned = showsSidebarPane(LocalConfiguration.current.screenWidthDp)
    LaunchedEffect(sidebarPinned, pad.pane) {
        // 侧栏常驻时左栏不再原地换成侧栏：回到打开它之前的那一栏
        if (sidebarPinned && pad.pane == PadPane.Sidebar) pad.closeSidebar()
    }
    val wikiVm = padWikiViewModel(vm)
    val onScope = padScopeHandler(vm, pad)

    Row(Modifier.fillMaxSize()) {
        if (sidebarPinned) {
            Box(Modifier.width(SIDEBAR_PANE_WIDTH_DP.dp).fillMaxHeight()) {
                PadSidebarPane(
                    vm = vm,
                    activeSourceId = if (pad.pane == PadPane.Source) pad.sourceId else null,
                    activeWiki = pad.pane == PadPane.Wiki,
                    settingsOpen = pad.settingsOpen,
                    onBack = null,
                    onScope = onScope,
                    onSelectDirectory = { dir ->
                        vm.selectDirectory(dir)
                        pad.showLibrary()
                    },
                    onTag = { tag ->
                        vm.selectTag(tag)
                        pad.showLibrary()
                    },
                    onStatus = { raw ->
                        vm.selectStatus(raw)
                        pad.showLibrary()
                    },
                    onToggleSettings = { toggleSettings(vm, pad) },
                )
            }
            VerticalDivider(color = colors.Border, thickness = 0.5.dp)
        }
        Box(Modifier.weight(1f).fillMaxHeight()) {
            ListDetailPaneScaffold(
                directive = navigator.scaffoldDirective,
                scaffoldState = navigator.scaffoldState,
                listPane = {
                    // AnimatedPane 只当标准 pane 容器用：双栏常显，没有转场可跑
                    AnimatedPane {
                        PadListPane(
                            vm = vm,
                            pad = pad,
                            wikiVm = wikiVm,
                            sidebarPinned = sidebarPinned,
                            onScope = onScope,
                            onChangeConnection = onChangeConnection,
                        )
                    }
                },
                detailPane = {
                    AnimatedPane {
                        Box(Modifier.fillMaxSize().background(colors.Bg)) {
                            PadDetailPane(vm = vm, pad = pad, wikiVm = wikiVm, onChangeConnection = onChangeConnection)
                        }
                    }
                },
            )
        }
    }

    // 系统返回键：右栏是设置就回详情 / 空态；左栏是侧栏 / 搜索 / 来源就回库列表；否则不拦（默认行为）。
    // 详情不占这层——列表常显，没有「返回列表」这一步。
    BackHandler(enabled = pad.settingsOpen || pad.pane != PadPane.Library) {
        when {
            pad.settingsOpen -> pad.settingsOpen = false
            else -> pad.showLibrary()
        }
    }

    if (confirmReset) {
        ResetDialog(onConfirm = {
            confirmReset = false
            vm.resetConnection()
        }, onDismiss = { confirmReset = false })
    }
}

/** 侧栏里点了一个范围行（常驻侧栏与原地换上的侧栏共用） */
@Composable
private fun padScopeHandler(vm: AppViewModel, pad: PadState): (ScopeAction) -> Unit = { action ->
    when (action) {
        ScopeAction.All -> {
            vm.selectDirectory(null)
            pad.showLibrary()
        }
        ScopeAction.Inbox -> {
            vm.selectDirectory("_inbox")
            pad.showLibrary()
        }
        ScopeAction.Starred -> {
            vm.selectStarred()
            pad.showLibrary()
        }
        // 修订 14：来源行进来源的条目列表（读 Mac 上保存下来的清单，只读），不是库过滤
        is ScopeAction.Source -> pad.showSource(action.raw)
        // 2026-12-01：Wiki 页列表（Mac 能看的手机也要能看）
        ScopeAction.Wiki -> pad.showWiki()
        // 2026-12-02：「微信文章」= 库目录「微信文章」的过滤，左栏换成库列表（同 Mac 侧栏顶部那一排）
        ScopeAction.Weixin -> {
            vm.selectDirectory(WEIXIN_DIRECTORY)
            pad.showLibrary()
        }
    }
}

/** Wiki 页里点了条目：回到「全部」并选中那一条（同 Mac 的 revealItem） */
private fun revealItemOnPad(vm: AppViewModel, pad: PadState, id: String) {
    vm.selectDirectory(null)
    pad.showLibrary()
    pad.open(id)
    vm.openItem(id)
}

/** 左栏：按 [PadState.pane] 五选一。侧栏不常驻时是「盖」在原来那一栏上的——侧栏按钮记下打开前是哪一栏，← 回去 */
@Composable
private fun PadListPane(
    vm: AppViewModel,
    pad: PadState,
    wikiVm: WikiViewModel,
    sidebarPinned: Boolean,
    onScope: (ScopeAction) -> Unit,
    onChangeConnection: () -> Unit,
) {
    // 侧栏常驻时顶栏不放侧栏按钮
    val openSidebar: (() -> Unit)? = if (sidebarPinned) null else pad::openSidebar
    val sidebarButton: (@Composable () -> Unit)? = openSidebar?.let { open -> { SidebarToggleButton(onClick = open) } }
    when (pad.pane) {
        PadPane.Library -> PadLibraryPane(
            vm = vm,
            selectedId = pad.selectedId,
            onOpenSidebar = openSidebar,
            onOpenSearch = pad::showSearch,
            onOpenItem = { id ->
                pad.open(id)
                vm.openItem(id)
            },
            onChangeConnection = onChangeConnection,
        )

        PadPane.Sidebar -> PadSidebarPane(
            vm = vm,
            activeSourceId = if (pad.sidebarFrom == PadPane.Source) pad.sourceId else null,
            activeWiki = pad.sidebarFrom == PadPane.Wiki,
            settingsOpen = pad.settingsOpen,
            onBack = pad::closeSidebar,
            onScope = onScope,
            onSelectDirectory = { dir ->
                vm.selectDirectory(dir)
                pad.showLibrary()
            },
            onTag = { tag ->
                vm.selectTag(tag)
                pad.showLibrary()
            },
            onStatus = { raw ->
                vm.selectStatus(raw)
                pad.showLibrary()
            },
            onToggleSettings = { toggleSettings(vm, pad) },
        )

        PadPane.Search -> SearchScreen(
            vm = vm,
            onBack = { pad.showLibrary() },
            // 结果留在左栏，可以一条条点着在右栏看
            onOpenItem = { id ->
                pad.open(id)
                vm.openItem(id)
            },
            onChangeConnection = onChangeConnection,
        )

        PadPane.Source -> {
            val sourceId = pad.sourceId ?: return
            val sourceVm = padSourceViewModel(vm, sourceId)
            SourceScreen(
                vm = sourceVm,
                onBack = null,
                onChangeConnection = onChangeConnection,
                // 已在库的那一条：右栏换成库里的那条的详情
                onOpenLibraryItem = { id ->
                    pad.sourceLibraryId = id
                    pad.sourcePreviewId = null
                    pad.settingsOpen = false
                    vm.openItem(id)
                },
                onOpenDetail = {},
                onPreview = { item ->
                    pad.sourcePreviewId = item.id
                    pad.sourceLibraryId = null
                    pad.settingsOpen = false
                },
                leading = sidebarButton,
                // 换了清单：右栏里上一条的内容收掉（新的清单旁边不该留着上一条的预览）
                onShelfSelected = {
                    pad.sourcePreviewId = null
                    pad.sourceLibraryId = null
                },
            )
        }

        PadPane.Wiki -> WikiListScreen(
            vm = wikiVm,
            leading = sidebarButton,
            onOpenPage = { slug ->
                pad.wikiSlug = slug
                pad.settingsOpen = false
                wikiVm.open(slug)
            },
            onChangeConnection = onChangeConnection,
            selectedSlug = pad.wikiSlug,
        )
    }
}

/** 右栏：设置 > 来源那边的内容 / Wiki 页 > 库的选中项 > 空态 */
@Composable
private fun PadDetailPane(vm: AppViewModel, pad: PadState, wikiVm: WikiViewModel, onChangeConnection: () -> Unit) {
    when {
        // 设置占着右栏：点左栏任一条目让位回去
        pad.settingsOpen -> SettingsScreen(vm = vm, onBack = null, onDisconnect = onChangeConnection)
        pad.pane == PadPane.Source -> {
            val sourceId = pad.sourceId
            if (sourceId == null) {
                DetailPlaceholder()
            } else {
                val sourceVm = padSourceViewModel(vm, sourceId)
                val preview = pad.sourcePreviewId?.let { id -> sourceVm.selected?.takeIf { it.id == id } }
                when {
                    // 点的是「已在库」的那一条：右栏是库里那条的详情
                    pad.sourceLibraryId != null -> DetailScreen(vm = vm, onBack = null, onChangeConnection = onChangeConnection)
                    // 未收藏的条目：来源预览——「收藏」只在它顶栏那一个位置
                    preview != null -> SourceDetailScreen(vm = sourceVm, onBack = null)
                    else -> DetailPlaceholder()
                }
            }
        }

        pad.pane == PadPane.Wiki -> {
            val slug = pad.wikiSlug
            if (slug == null) {
                DetailPlaceholder()
            } else {
                // 从别处回到 Wiki、或进程重建后：右栏补取那一页
                LaunchedEffect(slug) { wikiVm.open(slug) }
                WikiPageScreen(
                    vm = wikiVm,
                    onBack = null,
                    onOpenItem = { id -> revealItemOnPad(vm, pad, id) },
                    onChangeConnection = onChangeConnection,
                )
            }
        }

        else -> if (pad.selectedId == null) {
            // 以选中项为准，不读 vm.detailState 的残留：没有选中就是空态
            DetailPlaceholder()
        } else {
            DetailScreen(vm = vm, onBack = null, onChangeConnection = onChangeConnection)
        }
    }
}

/** pad 里的 Wiki ViewModel：挂在 [LibrarySession] 上（双栏没有 NavBackStackEntry 可挂） */
@Composable
private fun padWikiViewModel(vm: AppViewModel): WikiViewModel =
    viewModel(key = "pad-wiki", factory = WikiViewModel.factory(vm))

/** pad 双栏里来源的 ViewModel：同样挂在 [LibrarySession] 上，一个来源一个 */
@Composable
private fun padSourceViewModel(vm: AppViewModel, sourceId: String): SourceViewModel =
    viewModel(key = "pad-source:$sourceId", factory = SourceViewModel.factory(vm, sourceId))

// MARK: 断开确认（FR7.1 手动重置）：失败页的「改配置」和设置里的「断开连接」共用

@Composable
private fun ResetDialog(onConfirm: () -> Unit, onDismiss: () -> Unit) {
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("断开连接？") },
        text = { Text("将清除已保存的 host/port/token，回到扫码配对页。") },
        confirmButton = {
            TextButton(onClick = onConfirm) { Text("断开") }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) { Text("取消") }
        },
    )
}
