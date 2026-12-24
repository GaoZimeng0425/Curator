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
import dev.curator.reader.ui.connect.rememberPairingScanner
import dev.curator.reader.ui.theme.LocalReaderColors

/**
 * 设置屏（DESIGN-MOBILE「设置屏」）。「连接」段：当前地址、重新扫码、断开连接（[onDisconnect] 先弹确认）。
 * 「主题」段三选一（跟随系统/浅色/深色）：选中即 AppViewModel.setTheme 落 DataStore，ReaderTheme 读取即时全 UI 切换；
 * Grok 风：无分割线留白分组、选中 = Surf2 抬升底（同抽屉行口径）。
 * 手机 = NavHost 路由 "settings"；pad 双栏（修订 15）= 右栏，左栏常显，不放返回箭头。
 */
@Composable
fun SettingsScreen(vm: AppViewModel, onBack: (() -> Unit)?, onDisconnect: () -> Unit) {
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
            ConnectionSection(vm, onDisconnect)
            SectionTitle("主题")
            ThemeOptionRow(label = "跟随系统", mode = ThemeMode.System, vm = vm)
            ThemeOptionRow(label = "浅色", mode = ThemeMode.Light, vm = vm)
            ThemeOptionRow(label = "深色", mode = ThemeMode.Dark, vm = vm)
        }
    }
}

@Composable
private fun ConnectionSection(vm: AppViewModel, onDisconnect: () -> Unit) {
    val colors = LocalReaderColors.current
    val scan = rememberPairingScanner(vm)
    SectionTitle("连接")
    vm.connection?.let { connection ->
        SettingsRow(label = "当前地址") {
            // 只写地址，不露 token
            Text("${connection.host}:${connection.port}", fontSize = 13.sp, color = colors.T3)
        }
    }
    SettingsRow(
        label = if (vm.connecting) "连接中…" else "重新扫码",
        enabled = !vm.connecting,
        onClick = scan,
    )
    SettingsRow(label = "断开连接", enabled = !vm.connecting, onClick = onDisconnect)
    vm.connectError?.let { reason ->
        Text(
            reason,
            fontSize = 13.sp,
            color = colors.Err,
            modifier = Modifier.padding(horizontal = 28.dp, vertical = 6.dp),
        )
    }
}

@Composable
private fun SectionTitle(text: String) {
    Text(
        text,
        fontSize = 11.sp,
        color = LocalReaderColors.current.T3,
        modifier = Modifier.padding(horizontal = 28.dp, vertical = 10.dp),
    )
}

/** 主题单选行：选中多一个 Tint 小勾（状态色只做小点级点缀，总规矩 5）。 */
@Composable
private fun ThemeOptionRow(label: String, mode: ThemeMode, vm: AppViewModel) {
    val selected = vm.themeMode == mode
    SettingsRow(label = label, selected = selected, onClick = { vm.setTheme(mode) }) {
        if (selected) {
            Icon(Icons.Filled.Check, contentDescription = "当前主题", tint = LocalReaderColors.current.Tint)
        }
    }
}

/** 设置里的一行：左文字、右 [trailing]。选中 = Surf2 抬升底；没有 [onClick] = 只显示；[enabled] = false 时变淡、点不动。 */
@Composable
private fun SettingsRow(
    label: String,
    selected: Boolean = false,
    enabled: Boolean = true,
    onClick: (() -> Unit)? = null,
    trailing: @Composable () -> Unit = {},
) {
    val colors = LocalReaderColors.current
    // 交互态裁形（总规矩 7）：clip 先于 background/clickable
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 8.dp, vertical = 2.dp)
            .clip(RoundedCornerShape(12.dp))
            .background(if (selected) colors.Surf2 else Color.Transparent)
            .then(if (onClick != null) Modifier.clickable(enabled = enabled, onClick = onClick) else Modifier)
            .padding(horizontal = 20.dp, vertical = 13.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            label,
            fontSize = 14.sp,
            fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium,
            color = when {
                !enabled -> colors.T3
                selected -> colors.T1
                else -> colors.T2
            },
            modifier = Modifier.weight(1f),
        )
        trailing()
    }
}
