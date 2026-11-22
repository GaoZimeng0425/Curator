package dev.curator.reader.ui.theme

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.sp

/**
 * Grok 风深色主题（对齐 herdr-chat-bridge DESIGN.md v1.1 / Theme.kt 单点规范，2026-11-22 用户指令）：
 * 纯黑底；不画分割线（留白分组）；圆角 16-24；tint 只做点缀（链接/光标/小点）；
 * 大面积动作按钮一律浅底黑字；行卡片统一 Surf 底；层级靠字重不靠字号。
 */
object C {
    val Bg = Color(0xFF000000)
    val Surf = Color(0xFF17171B) // 行卡片底
    val Surf2 = Color(0xFF1F1F24) // 次级按钮 / 输入框 / 封面占位
    val Sheet = Color(0xFF131316) // 抽屉 sheet
    val Tint = Color(0xFF7AB6FF)
    val Ok = Color(0xFF4ADE80)
    val Warn = Color(0xFFFBBF24)
    val Err = Color(0xFFF87171)
    val T1 = Color(0xFFF4F4F5)
    val T2 = Color(0xFF9B9BA3)
    val T3 = Color(0xFF5F5F66)
    val Light = Color(0xFFF4F4F5) // 主按钮（浅底黑字，Grok 标志）
    val OnLight = Color(0xFF000000)
    val Border = Color(0xFF303036) // 描边小签边线
}

private val ReaderColorScheme = darkColorScheme(
    background = C.Bg,
    surface = C.Bg,
    surfaceVariant = C.Surf,
    surfaceContainer = C.Surf,
    surfaceContainerHigh = C.Surf2,
    secondaryContainer = C.Surf2,
    onSecondaryContainer = C.T1,
    primary = C.Tint,
    onPrimary = C.OnLight,
    error = C.Err,
    onBackground = C.T1,
    onSurface = C.T1,
    onSurfaceVariant = C.T2,
    outline = C.Border,
    outlineVariant = C.Border,
)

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

@Composable
fun ReaderTheme(content: @Composable () -> Unit) {
    MaterialTheme(
        colorScheme = ReaderColorScheme,
        typography = ReaderTypography,
        content = content,
    )
}
