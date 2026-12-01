package dev.curator.reader.ui.settings

import dev.curator.reader.ui.common.fadingEdges
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Check
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.curator.reader.data.ThemeMode
import dev.curator.reader.ui.AppViewModel
import dev.curator.reader.ui.common.ScreenHeader
import dev.curator.reader.ui.theme.LocalReaderColors

/**
 * 设置屏（DESIGN-MOBILE v1.2 修订 4）：「主题」段三选一（跟随系统/浅色/深色）。
 * 选中即 AppViewModel.setTheme 落 DataStore，ReaderTheme 读取即时全 UI 切换；
 * Grok 风：无分割线留白分组、选中 = Surf2 抬升底（同抽屉行口径）。
 * 手机 = NavHost 路由 "settings"；pad 双栏（修订 15）= 右栏，左栏常显，不放返回箭头。
 */
@Composable
fun SettingsScreen(vm: AppViewModel, onBack: (() -> Unit)?) {
    val colors = LocalReaderColors.current
    Column(modifier = Modifier.fillMaxSize()) {
        ScreenHeader(
            title = "设置",
            leading = onBack?.let { back -> {
                IconButton(onClick = back) {
                    Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "返回", tint = colors.T2)
                }
            } },
        )
        Column(
            modifier = Modifier
                .fillMaxSize()
                .fadingEdges()
                .verticalScroll(rememberScrollState()),
        ) {
            Text(
                "主题",
                fontSize = 11.sp,
                color = colors.T3,
                modifier = Modifier.padding(horizontal = 28.dp, vertical = 10.dp),
            )
            ThemeOptionRow(label = "跟随系统", mode = ThemeMode.System, vm = vm)
            ThemeOptionRow(label = "浅色", mode = ThemeMode.Light, vm = vm)
            ThemeOptionRow(label = "深色", mode = ThemeMode.Dark, vm = vm)
        }
    }
}

/** 单选行：选中 = Surf2 抬升底 + Tint 小勾（状态色只做小点级点缀，总规矩 5）。 */
@Composable
private fun ThemeOptionRow(label: String, mode: ThemeMode, vm: AppViewModel) {
    val colors = LocalReaderColors.current
    val selected = vm.themeMode == mode
    // 交互态裁形（总规矩 7）：clip 先于 background/clickable
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 8.dp, vertical = 2.dp)
            .clip(RoundedCornerShape(12.dp))
            .background(if (selected) colors.Surf2 else Color.Transparent)
            .clickable { vm.setTheme(mode) }
            .padding(horizontal = 20.dp, vertical = 13.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            label,
            fontSize = 14.sp,
            fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium,
            color = if (selected) colors.T1 else colors.T2,
            modifier = Modifier.weight(1f),
        )
        if (selected) {
            Icon(Icons.Filled.Check, contentDescription = "当前主题", tint = colors.Tint)
        }
    }
}
