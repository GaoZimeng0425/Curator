package dev.curator.reader.ui.theme

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.sp
import dev.curator.reader.data.ThemeMode

/**
 * Grok 风主题令牌（对齐 herdr-chat-bridge DESIGN.md v1.1 单点规范）：
 * 不画分割线（留白分组）；圆角 16-24；tint 只做点缀；大面积动作按钮一律反色底；
 * 行卡片统一 Surf 底；层级靠字重不靠字号。
 *
 * v1.2 修订 4（DESIGN-MOBILE）：色板从静态 `object C` 改为 `ReaderColors` 数据类 +
 * CompositionLocal 下发——深色=原 Grok 现值不变；浅色按 v1.2 令牌。全 UI 经
 * `LocalReaderColors.current` 取色，主题切换即时 recompose。
 */
data class ReaderColors(
    val Bg: Color,
    val Surf: Color, // 行卡片底
    val Surf2: Color, // 次级按钮 / 输入框 / 封面占位
    val Sheet: Color, // 抽屉 / 底弹 sheet
    val Tint: Color,
    val Ok: Color,
    val Warn: Color,
    val Err: Color,
    val T1: Color,
    val T2: Color,
    val T3: Color,
    val Light: Color, // 主按钮底（深色=浅底黑字 Grok 标志；浅色=反转深底，v1.2 令牌）
    val OnLight: Color,
    val Border: Color, // 描边小签边线
    val LedWants: Color, // 状态 LED 四色（v1.2 修订 3：想试/已装/在用/放弃，只做 ≤6dp 小点）
    val LedTried: Color,
    val LedUsing: Color,
    val LedAbandoned: Color,
    val isDark: Boolean = true, // 主题明暗标记（2026-11-23：WebView 内容算法暗化的开关依据）
)

/** 深色（Grok 纯黑，= 原静态 C 现值，v1.2：深色令牌不变） */
val DarkReaderColors = ReaderColors(
    Bg = Color(0xFF000000),
    Surf = Color(0xFF17171B),
    Surf2 = Color(0xFF1F1F24),
    Sheet = Color(0xFF131316),
    Tint = Color(0xFF7AB6FF),
    Ok = Color(0xFF4ADE80),
    Warn = Color(0xFFFBBF24),
    Err = Color(0xFFF87171),
    T1 = Color(0xFFF4F4F5),
    T2 = Color(0xFF9B9BA3),
    T3 = Color(0xFF5F5F66),
    Light = Color(0xFFF4F4F5),
    OnLight = Color(0xFF000000),
    Border = Color(0xFF303036),
    LedWants = Color(0xFF7AB6FF),
    LedTried = Color(0xFFA78BFA),
    LedUsing = Color(0xFF4ADE80),
    LedAbandoned = Color(0xFF5F5F66),
)

/**
 * 浅色（DESIGN-MOBILE v1.2 修订 4 令牌）：bg #FFFFFF · surf #F2F2F4 · surf2 #E7E7EB ·
 * sheet #FAFAFC · T1 #18181B · T2 #52525B · T3 #A1A1AA · border #E4E4E7 · tint #2F7BD9 ·
 * Ok #16A34A · Warn #D97706 · Err #DC2626 · 主按钮反转=深底白字（#18181B/#FFFFFF）。
 * LED 浅色变体未单列令牌，按同族取浅色可读值（想试=tint、已装=紫 500、在用=Ok、放弃=T3）。
 */
val LightReaderColors = ReaderColors(
    Bg = Color(0xFFFFFFFF),
    Surf = Color(0xFFF2F2F4),
    Surf2 = Color(0xFFE7E7EB),
    Sheet = Color(0xFFFAFAFC),
    Tint = Color(0xFF2F7BD9),
    Ok = Color(0xFF16A34A),
    Warn = Color(0xFFD97706),
    Err = Color(0xFFDC2626),
    T1 = Color(0xFF18181B),
    T2 = Color(0xFF52525B),
    T3 = Color(0xFFA1A1AA),
    Light = Color(0xFF18181B),
    OnLight = Color(0xFFFFFFFF),
    Border = Color(0xFFE4E4E7),
    LedWants = Color(0xFF2F7BD9),
    LedTried = Color(0xFF8B5CF6),
    LedUsing = Color(0xFF16A34A),
    LedAbandoned = Color(0xFFA1A1AA),
    isDark = false,
)

/** 全 UI 取色单点（v1.2 修订 4）：默认深色，ReaderTheme 按主题模式覆盖。 */
val LocalReaderColors = staticCompositionLocalOf { DarkReaderColors }

private fun readerScheme(c: ReaderColors, dark: Boolean) =
    if (dark) {
        darkColorScheme(
            background = c.Bg,
            surface = c.Bg,
            surfaceVariant = c.Surf,
            surfaceContainerLowest = c.Sheet,
            surfaceContainerLow = c.Sheet,
            surfaceContainer = c.Surf,
            surfaceContainerHigh = c.Surf2,
            surfaceContainerHighest = c.Surf2,
            secondaryContainer = c.Surf2,
            onSecondaryContainer = c.T1,
            primary = c.Tint,
            onPrimary = c.OnLight,
            error = c.Err,
            onBackground = c.T1,
            onSurface = c.T1,
            onSurfaceVariant = c.T2,
            outline = c.Border,
            outlineVariant = c.Border,
        )
    } else {
        lightColorScheme(
            background = c.Bg,
            surface = c.Bg,
            surfaceVariant = c.Surf,
            surfaceContainerLowest = c.Sheet,
            surfaceContainerLow = c.Sheet,
            surfaceContainer = c.Surf,
            surfaceContainerHigh = c.Surf2,
            surfaceContainerHighest = c.Surf2,
            secondaryContainer = c.Surf2,
            onSecondaryContainer = c.T1,
            primary = c.Tint,
            onPrimary = c.OnLight,
            error = c.Err,
            onBackground = c.T1,
            onSurface = c.T1,
            onSurfaceVariant = c.T2,
            outline = c.Border,
            outlineVariant = c.Border,
        )
    }

/** Grok 刻度（herdr typography token）：19sp 屏标题 / 14.5 行标题 / 12 次级 / 11 微标注。 */
private val ReaderTypography = Typography(
    titleLarge = TextStyle(fontSize = 19.sp, lineHeight = 26.sp, fontWeight = FontWeight.SemiBold),
    titleMedium = TextStyle(fontSize = 15.sp, lineHeight = 21.sp, fontWeight = FontWeight.SemiBold),
    titleSmall = TextStyle(fontSize = 14.5.sp, lineHeight = 20.sp, fontWeight = FontWeight.Medium),
    bodyLarge = TextStyle(fontSize = 14.5.sp, lineHeight = 21.sp),
    bodyMedium = TextStyle(fontSize = 13.sp, lineHeight = 19.sp),
    bodySmall = TextStyle(fontSize = 12.sp, lineHeight = 17.sp),
    labelLarge = TextStyle(fontSize = 12.5.sp, lineHeight = 17.sp, fontWeight = FontWeight.Medium),
    labelMedium = TextStyle(fontSize = 12.sp, lineHeight = 16.sp),
    labelSmall = TextStyle(fontSize = 11.sp, lineHeight = 15.sp),
)

/** 判定主题是否为深色（v1.2 修订 5：系统栏样式/WebView 底色共用口径）。 */
@Composable
fun isDarkTheme(mode: ThemeMode): Boolean = when (mode) {
    ThemeMode.Dark -> true
    ThemeMode.Light -> false
    ThemeMode.System -> isSystemInDarkTheme()
}

/**
 * 主题入口（v1.2 修订 4）：按模式解析深浅 → MaterialTheme 色板 + LocalReaderColors。
 * theme 默认 System（ShareActivity 等未接入状态流的旧调用可无参使用）。
 */
@Composable
fun ReaderTheme(
    theme: ThemeMode = ThemeMode.System,
    content: @Composable () -> Unit,
) {
    val dark = isDarkTheme(theme)
    val colors = if (dark) DarkReaderColors else LightReaderColors
    CompositionLocalProvider(LocalReaderColors provides colors) {
        MaterialTheme(
            colorScheme = readerScheme(colors, dark),
            typography = ReaderTypography,
            content = content,
        )
    }
}
