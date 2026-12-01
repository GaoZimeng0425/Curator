package dev.curator.reader.ui.pad

import androidx.compose.material3.adaptive.ExperimentalMaterial3AdaptiveApi
import androidx.compose.material3.adaptive.Posture
import androidx.compose.material3.adaptive.WindowAdaptiveInfo
import androidx.compose.material3.adaptive.layout.PaneScaffoldDirective
import androidx.compose.material3.adaptive.layout.calculatePaneScaffoldDirective
import androidx.window.core.ExperimentalWindowCoreApi
import androidx.window.core.layout.WindowSizeClass

/**
 * Pad 断点策略（修订 15，纯函数无 UI——消费者是 ReaderApp 的双栏 shell）：只看窗口宽度、不看设备型号。
 * 唯一断点 840dp（window-core Expanded 窗宽下界，同 herdr-chat-bridge）——839 及以下手机、840 起双栏。
 * Medium（600-839）刻意按手机算（含 Pad 竖屏）：directive 用 compact 假 info 计算，把语义钉在自己手里，
 * 不随库版本阈值漂移（adaptive 1.2.0 的 raw Medium 本就单栏）。
 * adaptive 1.2 API 与公开文档差异大（WindowSizeClass 来自 androidx.window.core、compute 是实验 API）——别按 1.3 文档改。
 */

/** 形态：Phone=单栏 NavHost（点条目 push 详情）；TwoPane=双栏常显。 */
enum class PadLayoutMode { Phone, TwoPane }

/** 唯一断点：Expanded 窗宽下界（不散落字面量）。 */
@OptIn(ExperimentalWindowCoreApi::class)
private val TWO_PANE_MIN_DP = WindowSizeClass.Companion.WIDTH_DP_EXPANDED_LOWER_BOUND

/** 窗宽 → 形态（唯一断点 840dp）。 */
fun padLayoutMode(minWidthDp: Int): PadLayoutMode =
    if (minWidthDp >= TWO_PANE_MIN_DP) PadLayoutMode.TwoPane else PadLayoutMode.Phone

/** 假 WindowAdaptiveInfo 构造：测试与 compact 兜底共用。 */
@OptIn(ExperimentalWindowCoreApi::class)
fun padWindowInfo(widthDp: Float, heightDp: Float): WindowAdaptiveInfo = WindowAdaptiveInfo(
    windowSizeClass = WindowSizeClass.compute(widthDp, heightDp),
    windowPosture = Posture(),
)

/** compact 假 info：非 Expanded 宽度一律按手机窗算 directive。 */
@OptIn(ExperimentalWindowCoreApi::class)
private val COMPACT_INFO = padWindowInfo(360f, 800f)

/** 策略 → PaneScaffoldDirective：双栏态用真实 info；手机态用 compact 假 info。 */
@OptIn(ExperimentalMaterial3AdaptiveApi::class)
fun paneScaffoldDirectiveFor(info: WindowAdaptiveInfo): PaneScaffoldDirective =
    calculatePaneScaffoldDirective(
        if (padLayoutMode(info.windowSizeClass.minWidthDp) == PadLayoutMode.TwoPane) info else COMPACT_INFO,
    )

/**
 * 侧栏常驻的窗宽下界（2026-12-01 用户：「不应该只有点击顶部才能出现分类」）：Pad 横屏（约 1360dp）放得下
 * 侧栏 | 列表 | 详情 三栏，与 Mac 同骨架；更窄的双栏（Pad 竖屏约 900dp）侧栏仍收在左栏顶部的按钮里。
 */
const val SIDEBAR_PANE_MIN_DP = 1200

/** 侧栏常驻的宽度 */
const val SIDEBAR_PANE_WIDTH_DP = 260

/** 窗宽 → 侧栏是否常驻（纯函数） */
fun showsSidebarPane(widthDp: Int): Boolean = widthDp >= SIDEBAR_PANE_MIN_DP
