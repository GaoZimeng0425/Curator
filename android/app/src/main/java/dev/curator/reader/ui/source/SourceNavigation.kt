package dev.curator.reader.ui.source

import androidx.compose.runtime.remember
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.navigation.NavController
import androidx.navigation.NavGraphBuilder
import androidx.navigation.compose.composable
import dev.curator.reader.ui.AppViewModel

/** 来源列表页路由（手机主 NavHost）：`id` = 来源 id（侧栏 scopes 里 `source:<raw>` 的 raw，如 bilibili / dia） */
const val SOURCE_ROUTE = "source/{id}"

/** 来源条目详情页路由（不在库里的那一条的预览）；看的是哪一条记在来源列表页那一段的 SourceViewModel 里 */
const val SOURCE_DETAIL_ROUTE = "source-detail"

/**
 * 不带路由参数的「来源」路径。修订 15 起 pad 双栏直接把 SourceScreen / SourceDetailScreen 放进左栏 / 右栏，
 * 不再经过路由（旧版 pad 全屏覆盖层曾拿它当起始目的地）；保留只为 [SOURCE_ROUTE] 的拼法有个出处。
 */
const val SOURCE_PAGE_ROUTE = "source"

/** 从库屏进某个来源的列表页（抽屉的「B 站」「Dia」两行） */
fun NavController.openSource(sourceId: String) {
    navigate("$SOURCE_PAGE_ROUTE/$sourceId")
}

/**
 * 来源目录的两段路由（列表 → 条目详情）：**手机主 NavHost** 用。pad 双栏（修订 15）不走路由——
 * 左栏 SourceScreen、右栏 SourceDetailScreen 由 ReaderApp 直接组合，选中项记在 PadState 上。
 * 两段共用列表页那一段持有的 [SourceViewModel]（详情页经父路由的 back stack entry 取）——
 * 收藏成功后「已在库」要同时落在列表那一行与详情页上，且不重拉列表。
 *
 * @param onCloseList 在列表页按返回（列表是这个 NavHost 的第一段）
 */
fun NavGraphBuilder.sourceRoutes(
    nav: NavController,
    appVm: AppViewModel,
    onChangeConnection: () -> Unit,
    onOpenLibraryItem: (String) -> Unit,
    onCloseList: () -> Unit,
) {
    composable(SOURCE_ROUTE) { entry ->
        val sourceId = entry.arguments?.getString("id") ?: ""
        val vm: SourceViewModel = viewModel(factory = SourceViewModel.factory(appVm, sourceId))
        SourceScreen(
            vm = vm,
            onBack = onCloseList,
            onChangeConnection = onChangeConnection,
            onOpenLibraryItem = onOpenLibraryItem,
            onOpenDetail = { nav.navigate(SOURCE_DETAIL_ROUTE) },
        )
    }
    composable(SOURCE_DETAIL_ROUTE) {
        // 详情页与列表页是同级的两段：取列表页那一段持有的 VM，自己不建（进程被回收后重建也走同一个工厂）
        val parent = remember { nav.getBackStackEntry(SOURCE_ROUTE) }
        val sourceId = parent.arguments?.getString("id") ?: ""
        val vm: SourceViewModel = viewModel(
            viewModelStoreOwner = parent,
            factory = SourceViewModel.factory(appVm, sourceId),
        )
        SourceDetailScreen(vm = vm, onBack = { nav.popBackStack() })
    }
}
