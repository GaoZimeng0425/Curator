package dev.curator.reader.ui.common

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil.compose.AsyncImage
import coil.compose.AsyncImagePainter
import dev.curator.reader.ui.theme.LocalReaderColors

// —— 通用 UI 标准件（对齐 herdr-chat-bridge Common.kt 单点规范，2026-11-22 UI 重构）——
// v1.2 修订 4：取色一律 LocalReaderColors.current（深/浅主题即时生效）。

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

/**
 * 横向滚动的左右缘渐隐（2026-12-01 用户：「横向滚动也应该有阴影, 宽度不足的时候, tab 会有滚动」）：
 * 只在那一侧还有内容时才淡——滑到最左左边不淡、滑到最右右边不淡、放得下两边都不淡。
 * 真 alpha mask（同 [fadingEdges]）；要放在 horizontalScroll 之前（作用于可视区，不随内容滚走）。
 */
fun Modifier.horizontalFadingEdges(state: androidx.compose.foundation.ScrollState, width: Dp = 28.dp): Modifier =
    graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen }
        .drawWithContent {
            drawContent()
            val w = width.toPx()
            if (size.width <= w * 2) return@drawWithContent
            val left = if (state.value > 0) w / size.width else 0f
            val right = if (state.value < state.maxValue) w / size.width else 0f
            if (left == 0f && right == 0f) return@drawWithContent
            drawRect(
                brush = Brush.horizontalGradient(
                    0f to (if (left > 0f) Color.Transparent else Color.Black),
                    left to Color.Black,
                    1f - right to Color.Black,
                    1f to (if (right > 0f) Color.Transparent else Color.Black),
                ),
                blendMode = BlendMode.DstIn,
            )
        }

/**
 * 页面大标题行（19sp，水平 20dp / 垂直 12dp；leading/trailing 挂图标钮）。
 * 总规矩 1：标题单行截断、永远是视觉主角；titleColor/titleWeight 为可选覆盖
 * （详情顶栏正文/原文两态一致，2026-11-23 起不再换态）。
 */
@Composable
fun ScreenHeader(
    title: String,
    leading: (@Composable () -> Unit)? = null,
    trailing: (@Composable () -> Unit)? = null,
    titleColor: Color? = null,
    titleWeight: FontWeight = FontWeight.SemiBold,
) {
    Row(
        Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        leading?.invoke()
        Text(
            title,
            fontSize = 19.sp,
            fontWeight = titleWeight,
            color = titleColor ?: Color.Unspecified,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f),
        )
        trailing?.invoke()
    }
}

/** 描边小签（标签/类型/状态字段，10.5sp；总规矩：不用 tint 铺文字标签）。 */
@Composable
fun Tag(text: String, modifier: Modifier = Modifier) {
    val colors = LocalReaderColors.current
    Text(
        text,
        fontSize = 10.5.sp,
        color = colors.T2,
        modifier = modifier
            .border(1.dp, colors.Border, RoundedCornerShape(7.dp))
            .padding(horizontal = 6.dp, vertical = 1.dp),
    )
}

/** 状态小点 + 文案（连接状态等；状态色只出现在 ≤7dp 小点上——总规矩 5）。 */
@Composable
fun DotLabel(color: Color, text: String, dotSize: Int = 7) {
    val colors = LocalReaderColors.current
    Row(verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.size(dotSize.dp).background(color, RoundedCornerShape(50)))
        Text("  $text", fontSize = 11.sp, color = colors.T2)
    }
}

/** 空态占位。 */
@Composable
fun EmptyState(text: String) {
    val colors = LocalReaderColors.current
    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
        Text(text, fontSize = 13.sp, color = colors.T2)
    }
}

/**
 * 主按钮（反色底，Grok 标志：深色主题浅底黑字/浅色主题深底白字）：24dp 圆角；
 * 总规矩 7 交互态裁形——clip 先于 clickable，涟漪裁进圆角。
 */
@Composable
fun PrimaryButton(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
) {
    val colors = LocalReaderColors.current
    Box(
        modifier = modifier
            .clip(RoundedCornerShape(24.dp))
            .background(if (enabled) colors.Light else colors.Surf2)
            .clickable(enabled = enabled, onClick = onClick)
            .padding(horizontal = 20.dp, vertical = 14.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            text,
            fontSize = 14.5.sp,
            fontWeight = FontWeight.Medium,
            color = if (enabled) colors.OnLight else colors.T3,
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
    val colors = LocalReaderColors.current
    Box(
        modifier = modifier
            .clip(RoundedCornerShape(16.dp))
            .background(colors.Surf2)
            .clickable(enabled = enabled, onClick = onClick)
            .padding(horizontal = 16.dp, vertical = 12.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(text, fontSize = 13.sp, color = if (enabled) colors.T1 else colors.T3)
    }
}

/**
 * 一体式胶囊分段（对齐 Mac 端 CapsuleSegmentPicker）：
 * **每段定宽**（默认 58dp，可调）——禁用 weight（weight 会瓜分父容器全部可用宽导致胶囊撑满，
 * 2026-11-23 真机实锤）；壳内反色底滑块 animateDpAsState 段间滑移；
 * 选中段文字 OnLight、未选中 T2。整壳 clip 裁形（总规矩 7）。
 */
@Composable
fun CapsuleSegments(
    options: List<String>,
    selected: Int,
    onSelect: (Int) -> Unit,
    modifier: Modifier = Modifier,
    segmentWidth: Dp = 58.dp,
    /** 每段各自的宽度（跟着文字走，如来源页的清单条）；不给 = 每段都是 [segmentWidth] */
    segmentWidths: List<Dp>? = null,
) {
    val colors = LocalReaderColors.current
    val widths = segmentWidths?.takeIf { it.size == options.size } ?: List(options.size) { segmentWidth }
    Box(
        modifier
            .clip(RoundedCornerShape(50))
            .border(1.dp, colors.Border, RoundedCornerShape(50))
            .padding(3.dp),
    ) {
        val offset by androidx.compose.animation.core.animateDpAsState(
            targetValue = widths.take(selected.coerceIn(0, widths.size)).fold(0.dp) { sum, w -> sum + w },
            label = "capsule-segment-thumb",
        )
        val thumbWidth by androidx.compose.animation.core.animateDpAsState(
            targetValue = widths.getOrElse(selected) { segmentWidth },
            label = "capsule-segment-thumb-width",
        )
        // 滑块层先声明=垫底；matchParentSize 不参与测高（高度由文字行决定）
        Box(Modifier.matchParentSize()) {
            Box(
                Modifier
                    .offset(x = offset)
                    .fillMaxHeight()
                    .width(thumbWidth)
                    .clip(RoundedCornerShape(50))
                    .background(colors.Light),
            )
        }
        Row {
            options.forEachIndexed { index, label ->
                Box(
                    Modifier
                        .width(widths[index])
                        .clickable(enabled = selected != index) { onSelect(index) }
                        .padding(vertical = 6.dp),
                    contentAlignment = Alignment.Center,
                ) {
                    Text(
                        label,
                        fontSize = 12.sp,
                        fontWeight = if (index == selected) FontWeight.Medium else FontWeight.Normal,
                        color = if (index == selected) colors.OnLight else colors.T2,
                    )
                }
            }
        }
    }
}

/**
 * 可点行卡片壳（herdr RowCard 同构）：外距 16/3 + Surf 底 16 圆角 + 内距 12/10；
 * clip 先于 background/clickable（总规矩 7 交互态裁形）。
 * selected（修订 15，pad 双栏用）= 列表里当前打开的那一条：Surf2 抬升底 + 1dp 描边，与抽屉里选中行同一种抬升；
 * 手机上没有这个状态。
 */
@Composable
fun CardSurface(
    onClick: (() -> Unit)?,
    modifier: Modifier = Modifier,
    shape: RoundedCornerShape = RoundedCornerShape(16.dp),
    selected: Boolean = false,
    content: @Composable androidx.compose.foundation.layout.RowScope.() -> Unit,
) {
    val colors = LocalReaderColors.current
    val base = modifier
        .fillMaxWidth()
        .padding(horizontal = 16.dp, vertical = 3.dp)
    val shaped = base
        .clip(shape)
        .background(if (selected) colors.Surf2 else colors.Surf)
        // 选中态的边线画在裁形之内
        .then(if (selected) Modifier.border(1.dp, colors.Border, shape) else Modifier)
    (if (onClick != null) shaped.clickable(onClick = onClick) else shaped)
        .padding(horizontal = 12.dp, vertical = 10.dp)
        .let { Row(verticalAlignment = Alignment.CenterVertically, modifier = it, content = content) }
}

// MARK: 详情的版式（修订 15）

/** 详情内容列的最大宽：照 Mac 端 Markdown 正文的行长（约 50 个汉字一行）；栏比它窄时铺满（手机上不触发）。 */
val DetailMaxWidth = 760.dp

/** 详情头图限高：16:9 的头图最高这么高，超了按高度收窄并居中——不在 pad 的宽栏上占掉半屏；更窄的栏里不触发。 */
val DetailCoverMaxHeight = 280.dp

/**
 * 详情头图（库详情与来源详情共用这一张）：16:9、16dp 圆角，限高 [DetailCoverMaxHeight]、水平居中；
 * 无封面不占位，加载失败静默收起（不留空白占位）。
 */
@Composable
fun DetailCoverImage(model: Any?) {
    if (model == null) return
    var visible by remember(model) { mutableStateOf(true) }
    if (!visible) return
    Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.TopCenter) {
        AsyncImage(
            model = model,
            contentDescription = null,
            contentScale = ContentScale.Crop,
            modifier = Modifier
                .heightIn(max = DetailCoverMaxHeight)
                .aspectRatio(16f / 9f)
                .clip(RoundedCornerShape(16.dp)),
            onState = { state ->
                if (state is AsyncImagePainter.State.Error) visible = false
            },
        )
    }
}

/**
 * 顶栏图标按钮（2026-12-01 用户：「顶部样式不好看, 根本看不出来能点击」）：36dp 圆形 Surf2 底 + T1 图标，
 * 一眼看得出是按钮；按下有涟漪（clip 先于 clickable）。顶栏的侧栏 / 搜索 / 清除过滤都用它。
 */
@Composable
fun HeaderIconButton(
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    contentDescription: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val colors = LocalReaderColors.current
    Box(
        modifier = modifier
            .size(36.dp)
            .clip(androidx.compose.foundation.shape.CircleShape)
            .background(colors.Surf2)
            .clickable(onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        androidx.compose.material3.Icon(icon, contentDescription = contentDescription, tint = colors.T1, modifier = Modifier.size(20.dp))
    }
}
