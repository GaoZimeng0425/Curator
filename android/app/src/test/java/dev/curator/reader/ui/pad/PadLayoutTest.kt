package dev.curator.reader.ui.pad

import androidx.compose.material3.adaptive.ExperimentalMaterial3AdaptiveApi
import androidx.compose.material3.adaptive.layout.calculatePaneScaffoldDirective
import org.junit.Assert.assertEquals
import org.junit.Test

/** Pad 断点策略（修订 15）：唯一断点 840dp——839→手机、840→双栏、600（Medium）→手机；非 Expanded 一律按 compact 假 info 算 directive。 */
@OptIn(ExperimentalMaterial3AdaptiveApi::class)
class PadLayoutTest {

    // —— 断点策略：边界全覆盖 ——

    @Test fun `839 及以下手机`() {
        assertEquals(PadLayoutMode.Phone, padLayoutMode(minWidthDp = 839))
        assertEquals(PadLayoutMode.Phone, padLayoutMode(minWidthDp = 600))
        assertEquals(PadLayoutMode.Phone, padLayoutMode(minWidthDp = 360))
        assertEquals(PadLayoutMode.Phone, padLayoutMode(minWidthDp = 0))
    }

    @Test fun `840 及以上双栏`() {
        assertEquals(PadLayoutMode.TwoPane, padLayoutMode(minWidthDp = 840))
        assertEquals(PadLayoutMode.TwoPane, padLayoutMode(minWidthDp = 1280))
        assertEquals(PadLayoutMode.TwoPane, padLayoutMode(minWidthDp = 2000))
    }

    // —— directive 选择器：策略 → PaneScaffoldDirective ——

    @Test fun `Expanded 窗宽用真实 info 算出双栏`() {
        val directive = paneScaffoldDirectiveFor(padWindowInfo(1280f, 800f))
        assertEquals(2, directive.maxHorizontalPartitions)
    }

    @Test fun `竖屏 Expanded 旋转无关仍双栏`() {
        // 断点只看窗宽，高度（旋转）无关
        assertEquals(PadLayoutMode.TwoPane, padLayoutMode(minWidthDp = 840))
        assertEquals(2, paneScaffoldDirectiveFor(padWindowInfo(840f, 1280f)).maxHorizontalPartitions)
    }

    @Test fun `Medium 窗宽强制 compact 假 info 单栏`() {
        // 实证（adaptive 1.2.0）：raw Medium(600dp) 本就单栏；选择器保留 compact 强制 = 把语义钉在自己手里
        val rawMedium = calculatePaneScaffoldDirective(padWindowInfo(600f, 800f))
        assertEquals(1, rawMedium.maxHorizontalPartitions)
        assertEquals(1, paneScaffoldDirectiveFor(padWindowInfo(600f, 800f)).maxHorizontalPartitions)
    }

    @Test fun `compact 窗宽单栏`() {
        val directive = paneScaffoldDirectiveFor(padWindowInfo(360f, 800f))
        assertEquals(1, directive.maxHorizontalPartitions)
    }
}
