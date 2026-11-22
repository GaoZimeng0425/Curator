package dev.curator.reader.ui.common

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.curator.reader.ui.theme.C

// —— 通用 UI 标准件（对齐 herdr-chat-bridge Common.kt 单点规范，2026-11-22 UI 重构） ——

/**
 * 列表上下缘渐隐（herdr 标准件，真 alpha mask：Offscreen 合成 + DstIn，
 * 不依赖背景色）。刻度 = DESIGN.md token：top 20dp / bottom 28dp；
 * 内容高度不超两段 fade 之和时不处理（短列表不整段透明）。
 */
fun Modifier.fadingEdges(top: Dp = 20.dp, bottom: Dp = 28.dp): Modifier =
    graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen }
        .drawWithContent {
            val t = top.toPx()
            val b = bottom.toPx()
            drawContent()
            if (size.height > t + b) {
                drawRect(
                    brush = Brush.verticalGradient(
                        0f to Color.Transparent,
                        t / size.height to Color.Black,
                        1f - b / size.height to Color.Black,
                        1f to Color.Transparent,
                    ),
                    blendMode = BlendMode.DstIn,
                )
            }
        }

/** 页面大标题行（19sp semibold，水平 20dp / 垂直 12dp；leading/trailing 挂图标钮）。 */
@Composable
fun ScreenHeader(
    title: String,
    leading: (@Composable () -> Unit)? = null,
    trailing: (@Composable () -> Unit)? = null,
) {
    Row(
        Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        leading?.invoke()
        Text(
            title,
            fontSize = 19.sp,
            fontWeight = FontWeight.SemiBold,
            modifier = Modifier.weight(1f),
        )
        trailing?.invoke()
    }
}

/** 描边小签（标签/类型/状态字段，10.5sp；总规矩：不用 tint 铺文字标签）。 */
@Composable
fun Tag(text: String, modifier: Modifier = Modifier) {
    Text(
        text,
        fontSize = 10.5.sp,
        color = C.T2,
        modifier = modifier
            .border(1.dp, C.Border, RoundedCornerShape(7.dp))
            .padding(horizontal = 6.dp, vertical = 1.dp),
    )
}

/** 状态小点 + 文案（连接状态等；状态色只出现在 ≤7dp 小点上——总规矩 5）。 */
@Composable
fun DotLabel(color: Color, text: String, dotSize: Int = 7) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.size(dotSize.dp).background(color, RoundedCornerShape(50)))
        Text("  $text", fontSize = 11.sp, color = C.T2)
    }
}

/** 空态占位。 */
@Composable
fun EmptyState(text: String) {
    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
        Text(text, fontSize = 13.sp, color = C.T2)
    }
}

/**
 * 主按钮（浅底黑字，Grok 标志）：24dp 圆角 + 52dp 高；总规矩 7 交互态裁形——
 * clip 先于 clickable，涟漪裁进圆角。
 */
@Composable
fun PrimaryButton(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
) {
    Box(
        modifier = modifier
            .clip(RoundedCornerShape(24.dp))
            .background(if (enabled) C.Light else C.Surf2)
            .clickable(enabled = enabled, onClick = onClick)
            .padding(horizontal = 20.dp, vertical = 14.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            text,
            fontSize = 14.5.sp,
            fontWeight = FontWeight.Medium,
            color = if (enabled) C.OnLight else C.T3,
        )
    }
}

/** 次按钮（Surf2 底 + T1 字，16dp 圆角）——替代 OutlinedButton 的同位组件。 */
@Composable
fun GhostButton(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
) {
    Box(
        modifier = modifier
            .clip(RoundedCornerShape(16.dp))
            .background(C.Surf2)
            .clickable(enabled = enabled, onClick = onClick)
            .padding(horizontal = 16.dp, vertical = 12.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(text, fontSize = 13.sp, color = if (enabled) C.T1 else C.T3)
    }
}

/**
 * 可点行卡片壳（herdr RowCard 同构）：外距 16/3 + Surf 底 16 圆角 + 内距 12/10；
 * clip 先于 background/clickable（总规矩 7 交互态裁形）。
 */
@Composable
fun CardSurface(
    onClick: (() -> Unit)?,
    modifier: Modifier = Modifier,
    shape: RoundedCornerShape = RoundedCornerShape(16.dp),
    content: @Composable androidx.compose.foundation.layout.RowScope.() -> Unit,
) {
    val base = modifier
        .fillMaxWidth()
        .padding(horizontal = 16.dp, vertical = 3.dp)
    val shaped = base
        .clip(shape)
        .background(C.Surf)
    (if (onClick != null) shaped.clickable(onClick = onClick) else shaped)
        .padding(horizontal = 12.dp, vertical = 10.dp)
        .let { Row(verticalAlignment = Alignment.CenterVertically, modifier = it, content = content) }
}
