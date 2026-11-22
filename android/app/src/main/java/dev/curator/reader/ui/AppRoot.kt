package dev.curator.reader.ui

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.windowsizeclass.WindowSizeClass
import androidx.compose.material3.windowsizeclass.WindowWidthSizeClass
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.composable
import androidx.navigation.compose.rememberNavController
import dev.curator.reader.ui.connect.ConnectScreen
import dev.curator.reader.ui.detail.DetailScreen
import dev.curator.reader.ui.library.LibraryScreen
import dev.curator.reader.ui.search.SearchScreen
import dev.curator.reader.ui.theme.C

/**
 * 应用根（FR7.1/FR8.1）：无连接 → 连接屏；已连接 → 库浏览。
 * 布局按 WindowSizeClass 分流：手机单栏 NavHost 导航；pad 扩展态 list-detail 双栏。
 */
@Composable
fun ReaderApp(windowSize: WindowSizeClass) {
    val vm: AppViewModel = viewModel()
    // 安全距离单点：恒定黑底铺满全屏（系统栏区域也是黑，视觉无缝），
    // 内容统一 safeDrawingPadding 退避状态栏/导航条/挖孔——修「没有安全距离」。
    Surface(Modifier.fillMaxSize(), color = C.Bg) {
        Box(Modifier.fillMaxSize().safeDrawingPadding()) {
            val connection = vm.connection
            if (connection == null) {
                ConnectScreen(vm)
            } else if (windowSize.widthSizeClass == WindowWidthSizeClass.Expanded) {
                TwoPaneRoot(vm)
            } else {
                PhoneRoot(vm)
            }
        }
    }
}

// MARK: 手机单栏（FR8.1 首验形态）

@Composable
private fun PhoneRoot(vm: AppViewModel) {
    val nav = rememberNavController()
    var confirmReset by remember { mutableStateOf(false) }
    val changeConnection = { confirmReset = true }

    NavHost(navController = nav, startDestination = "library") {
        composable("library") {
            LibraryScreen(
                vm = vm,
                onOpenItem = { id ->
                    vm.openItem(id)
                    nav.navigate("detail")
                },
                onOpenSearch = { nav.navigate("search") },
                onChangeConnection = changeConnection,
            )
        }
        composable("detail") {
            DetailScreen(vm = vm, onBack = { nav.popBackStack() }, onChangeConnection = changeConnection)
        }
        composable("search") {
            SearchScreen(
                vm = vm,
                onBack = { nav.popBackStack() },
                onOpenItem = { id ->
                    vm.openItem(id)
                    nav.navigate("detail")
                },
                onChangeConnection = changeConnection,
            )
        }
    }

    if (confirmReset) {
        ResetDialog(onConfirm = {
            confirmReset = false
            vm.resetConnection()
        }, onDismiss = { confirmReset = false })
    }
}

// MARK: pad 扩展态双栏（FR8.1）

@Composable
private fun TwoPaneRoot(vm: AppViewModel) {
    var confirmReset by remember { mutableStateOf(false) }
    var showSearch by remember { mutableStateOf(false) }

    Row(Modifier.fillMaxSize()) {
        Box(Modifier.weight(0.42f).fillMaxSize()) {
            LibraryScreen(
                vm = vm,
                onOpenItem = { id -> vm.openItem(id) },
                onOpenSearch = { showSearch = true },
                onChangeConnection = { confirmReset = true },
            )
        }
        Box(Modifier.weight(0.58f).fillMaxSize()) {
            DetailScreen(vm = vm, onBack = null, onChangeConnection = { confirmReset = true })
        }
    }

    if (showSearch) {
        // pad 态搜索以全屏覆盖呈现（FR3.1 双栏兼容）；点结果即入右栏详情
        androidx.compose.ui.window.Dialog(onDismissRequest = { showSearch = false }) {
            Surface(Modifier.fillMaxSize(), color = C.Bg) {
                SearchScreen(
                    vm = vm,
                    onBack = { showSearch = false },
                    onOpenItem = { id ->
                        vm.openItem(id)
                        showSearch = false
                    },
                    onChangeConnection = {
                        showSearch = false
                        confirmReset = true
                    },
                )
            }
        }
    }

    if (confirmReset) {
        ResetDialog(onConfirm = {
            confirmReset = false
            vm.resetConnection()
        }, onDismiss = { confirmReset = false })
    }
}

// MARK: 改配置确认（FR7.1 手动重置）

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
