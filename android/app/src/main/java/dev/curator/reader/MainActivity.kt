package dev.curator.reader

import android.graphics.Color
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.material3.windowsizeclass.ExperimentalMaterial3WindowSizeClassApi
import androidx.compose.material3.windowsizeclass.calculateWindowSizeClass
import androidx.compose.runtime.DisposableEffect
import androidx.lifecycle.viewmodel.compose.viewModel
import dev.curator.reader.ui.AppViewModel
import dev.curator.reader.ui.ReaderApp
import dev.curator.reader.ui.theme.ReaderTheme
import dev.curator.reader.ui.theme.isDarkTheme

/**
 * 唯一入口 Activity（FR2/FR8.1）：WindowSizeClass 在此计算后下发——
 * 手机单栏 / pad 双栏由 ReaderApp 分流。
 * 主题（v1.2 修订 4/5）：AppViewModel.themeMode → ReaderTheme 全 UI 生效；
 * 系统栏样式随主题动态调整（深色=透明底亮图标；浅色=SystemBarStyle.light 暗图标）。
 */
class MainActivity : ComponentActivity() {
    @OptIn(ExperimentalMaterial3WindowSizeClassApi::class)
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // 组合前先按系统深浅落一版默认样式，避免首帧闪错；随后随主题状态覆盖
        enableEdgeToEdge()
        setContent {
            val vm: AppViewModel = viewModel()
            ReaderTheme(theme = vm.themeMode) {
                // 系统栏随主题（v1.2 修订 5）：System 模式跟系统深浅联动
                val dark = isDarkTheme(vm.themeMode)
                DisposableEffect(dark) {
                    enableEdgeToEdge(
                        statusBarStyle = if (dark) {
                            SystemBarStyle.dark(Color.TRANSPARENT)
                        } else {
                            SystemBarStyle.light(Color.TRANSPARENT, Color.TRANSPARENT)
                        },
                        navigationBarStyle = if (dark) {
                            SystemBarStyle.dark(Color.TRANSPARENT)
                        } else {
                            SystemBarStyle.light(Color.TRANSPARENT, Color.TRANSPARENT)
                        },
                    )
                    onDispose { }
                }
                ReaderApp(windowSize = calculateWindowSizeClass(this))
            }
        }
    }
}
