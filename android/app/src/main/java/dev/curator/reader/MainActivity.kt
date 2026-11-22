package dev.curator.reader

import android.graphics.Color
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.material3.windowsizeclass.ExperimentalMaterial3WindowSizeClassApi
import androidx.compose.material3.windowsizeclass.calculateWindowSizeClass
import dev.curator.reader.ui.ReaderApp
import dev.curator.reader.ui.theme.ReaderTheme

/**
 * 唯一入口 Activity（FR2/FR8.1）：WindowSizeClass 在此计算后下发——
 * 手机单栏 / pad 双栏由 ReaderApp 分流。
 * 恒定深色（Grok 纯黑底）：系统栏强制 dark 透明样式=亮色图标，不随系统深浅色翻车。
 */
class MainActivity : ComponentActivity() {
    @OptIn(ExperimentalMaterial3WindowSizeClassApi::class)
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge(
            statusBarStyle = SystemBarStyle.dark(Color.TRANSPARENT),
            navigationBarStyle = SystemBarStyle.dark(Color.TRANSPARENT),
        )
        setContent {
            ReaderTheme {
                ReaderApp(windowSize = calculateWindowSizeClass(this))
            }
        }
    }
}
