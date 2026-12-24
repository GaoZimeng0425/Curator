package dev.curator.reader.ui.gallery

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.curator.reader.ui.detail.BodyImage
import dev.curator.reader.ui.detail.openSource
import dev.curator.reader.ui.theme.LocalReaderColors
import kotlinx.coroutines.flow.first

private const val CHROME_FADE_MS = 200

/** 顶部控件占的高度（不含系统栏）：留白 8 + 按钮 40 + 与图的间隔 6 */
internal val ViewerTopHeight = 54.dp

/** 底部控件占的高度（不含系统栏）：与图的间隔 20 + 图注 36 + 留白 8，多张时再加间隔 6 + 缩略图 60 */
internal fun viewerBottomHeight(hasFilm: Boolean): Dp = if (hasFilm) 130.dp else 64.dp

private val FilmHeight = 52.dp
private val FilmWidth = 44.dp
private val FilmCurrentWidth = 72.dp
private val FilmMargin = 20.dp

/** 大图页上下的控件。[page] 是 [images] 里的第几张；只有一张时不出页码和缩略图 */
@Composable
internal fun ViewerChrome(
    isShown: Boolean,
    images: List<BodyImage>,
    page: Int,
    isDark: Boolean,
    film: LazyListState,
    onClose: () -> Unit,
    onSelect: (Int) -> Unit,
) {
    AnimatedVisibility(isShown, enter = fadeIn(tween(CHROME_FADE_MS)), exit = fadeOut(tween(CHROME_FADE_MS))) {
        val black = LocalReaderColors.current.Bg.copy(alpha = 0.82f)
        Box(Modifier.fillMaxSize()) {
            // 平时下面就是黑底，看不出这层渐变；图放大后或横屏时控件叠在图上，靠它看清
            TopBar(
                pageLabel = if (images.size > 1) "${page + 1} / ${images.size}" else null,
                onClose = onClose,
                modifier = Modifier
                    .align(Alignment.TopCenter)
                    .background(Brush.verticalGradient(listOf(black, Color.Transparent)))
                    .windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Top + WindowInsetsSides.Horizontal)),
            )
            Column(
                verticalArrangement = Arrangement.spacedBy(6.dp),
                modifier = Modifier
                    .align(Alignment.BottomCenter)
                    .background(Brush.verticalGradient(listOf(Color.Transparent, black)))
                    .windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Bottom + WindowInsetsSides.Horizontal))
                    .padding(bottom = 8.dp),
            ) {
                CaptionBar(images[page])
                if (images.size > 1) Film(images, page, isDark, film, onSelect)
            }
        }
    }
}

@Composable
private fun TopBar(pageLabel: String?, onClose: () -> Unit, modifier: Modifier) {
    val colors = LocalReaderColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.SpaceBetween,
        modifier = modifier.fillMaxWidth().padding(start = 14.dp, end = 20.dp, top = 8.dp, bottom = 6.dp),
    ) {
        Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier
                .size(40.dp)
                .clip(CircleShape)
                .background(colors.Surf2.copy(alpha = 0.82f))
                .clickable(onClick = onClose),
        ) {
            Icon(Icons.Filled.Close, contentDescription = "关闭大图", tint = colors.T1, modifier = Modifier.size(22.dp))
        }
        // 数字等宽，翻页时不左右抖
        pageLabel?.let { Text(it, color = colors.T1, style = TextStyle(fontSize = 14.sp, fontFeatureSettings = "tnum")) }
    }
}

/** 图注一行；图带链接的右边出「打开链接」，打不开时就地说 */
@Composable
private fun CaptionBar(image: BodyImage) {
    val colors = LocalReaderColors.current
    val context = LocalContext.current
    var hasFailed by remember(image.url) { mutableStateOf(false) }
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(14.dp),
        modifier = Modifier.fillMaxWidth().padding(horizontal = 20.dp).heightIn(min = 36.dp),
    ) {
        Text(
            if (hasFailed) "没有能打开这个链接的应用" else image.caption.orEmpty(),
            fontSize = 14.sp,
            lineHeight = 20.sp,
            color = if (hasFailed) colors.Err else colors.T1,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f),
        )
        image.link?.let { link ->
            Text(
                "打开链接",
                fontSize = 12.5.sp,
                lineHeight = 18.sp,
                color = colors.T1,
                modifier = Modifier
                    .clip(RoundedCornerShape(50))
                    .background(colors.Border)
                    .clickable { hasFailed = !openSource(context, link) }
                    .padding(horizontal = 14.dp, vertical = 8.dp),
            )
        }
    }
}

/** 底部一排缩略图，当前那张宽一些、带白框，自动滚到中间 */
@Composable
private fun Film(images: List<BodyImage>, page: Int, isDark: Boolean, state: LazyListState, onSelect: (Int) -> Unit) {
    val density = LocalDensity.current
    var isPlaced by remember { mutableStateOf(false) }
    LaunchedEffect(page, images.size) {
        val viewport = snapshotFlow { state.layoutInfo.viewportSize.width }.first { it > 0 }
        val offset = with(density) { centeringOffset(viewport, FilmCurrentWidth.roundToPx(), FilmMargin.roundToPx()) }
        if (isPlaced) state.animateScrollToItem(page, offset)
        // 滚的时候两张的宽度也在变，最后对准一次
        state.scrollToItem(page, offset)
        isPlaced = true
    }
    LazyRow(
        state = state,
        contentPadding = PaddingValues(horizontal = FilmMargin, vertical = 4.dp),
        horizontalArrangement = Arrangement.spacedBy(6.dp),
        modifier = Modifier.fillMaxWidth(),
    ) {
        itemsIndexed(images, key = { _, image -> image.url }) { index, image ->
            FilmItem(image, image.address(isDark), "第 ${index + 1} 张", isCurrent = index == page) { onSelect(index) }
        }
    }
}

@Composable
private fun FilmItem(image: BodyImage, address: String, label: String, isCurrent: Boolean, onClick: () -> Unit) {
    val colors = LocalReaderColors.current
    val shape = RoundedCornerShape(7.dp)
    val width by animateDpAsState(if (isCurrent) FilmCurrentWidth else FilmWidth, tween(CHROME_FADE_MS), label = "film-width")
    GalleryImage(
        request = rememberThumbRequest(address, image.shown),
        address = address,
        contentDescription = label,
        modifier = Modifier
            .size(width, FilmHeight)
            .alpha(if (isCurrent) 1f else 0.5f)
            .clip(shape)
            .background(colors.Surf2)
            .clickable(onClick = onClick)
            .then(if (isCurrent) Modifier.border(2.dp, colors.T1, shape) else Modifier),
        spinnerSize = 14.dp,
        spinnerColor = colors.T1,
    )
}
