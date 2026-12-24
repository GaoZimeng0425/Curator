package dev.curator.reader.ui.gallery

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.layout
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.curator.reader.ui.common.DetailCoverMaxHeight
import dev.curator.reader.ui.common.ImagePhase
import dev.curator.reader.ui.common.RetryHint
import dev.curator.reader.ui.detail.BodyImage
import dev.curator.reader.ui.theme.LocalReaderColors

private val RowThumbCorner = 6.dp

/**
 * 详情标题下的图（2026-12-24 用户选定「图排在最前」）：两张以上是一条横滑的图条；
 * 只有一张就按原比例占一行；没有就什么都不出。[margin] 是详情页左右的留白，图条要顶到屏幕边。
 */
@Composable
fun DetailPictures(pictures: List<BodyImage>, home: GalleryHome, margin: Dp) {
    val ledger = LocalGallery.current.ledger
    val isDark = LocalReaderColors.current.isDark
    if (pictures.isEmpty()) return
    if (pictures.size == 1) {
        BoxWithConstraints(
            modifier = Modifier.fillMaxWidth().onGloballyPositioned { home.row = it },
            contentAlignment = Alignment.TopCenter,
        ) {
            val picture = pictures.single()
            PictureTile(picture, 0, singleSize(ledger.ratio(picture.address(isDark)), maxWidth, DetailCoverMaxHeight), home)
        }
        return
    }
    val height = stripHeight(pictures.map { ledger.ratio(it.address(isDark)) })
    LazyRow(
        state = home.strip,
        modifier = Modifier.bleed(margin).height(height).onGloballyPositioned { home.row = it },
        contentPadding = PaddingValues(horizontal = margin),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        itemsIndexed(pictures, key = { _, picture -> picture.url }) { index, picture ->
            val width = stripWidth(ledger.ratio(picture.address(isDark)), height)
            PictureTile(picture, index, DpSize(width, height), home)
        }
    }
}

/** 左右各伸出父容器的留白 [by] */
private fun Modifier.bleed(by: Dp): Modifier = layout { measurable, constraints ->
    val extra = by.roundToPx()
    val width = constraints.maxWidth + extra * 2
    val row = measurable.measure(constraints.copy(minWidth = width, maxWidth = width))
    layout(constraints.maxWidth, row.height) { row.place(-extra, 0) }
}

@Composable
private fun PictureTile(picture: BodyImage, index: Int, size: DpSize, home: GalleryHome) {
    val gallery = LocalGallery.current
    val colors = LocalReaderColors.current
    val address = picture.address(colors.isDark)
    var phase by remember(address) { mutableStateOf<ImagePhase>(ImagePhase.Loading) }
    DisposableEffect(home, picture.url) {
        onDispose { home.forget(picture.url) }
    }
    GalleryImage(
        request = rememberTileRequest(address, picture.shown),
        address = address,
        contentDescription = captionOf(picture, index),
        modifier = Modifier
            .size(size)
            .onGloballyPositioned { home.place(picture.url, it) }
            // 大图开着时，图条里的这张就是被拿起来的那张
            .graphicsLayer { alpha = if (gallery.viewer.currentKey == picture.url) 0f else 1f }
            .clip(RoundedCornerShape(TileCorner))
            .background(colors.Surf)
            .clickable { if (phase == ImagePhase.Failed) gallery.ledger.retry(address) else home.open(picture.url) },
        onPhase = { phase = it },
    ) { RetryHint() }
}

/** 正文里的一处图：一行小图加图注，点了打开大图。[index] 是它在 [pictures] 里排第几 */
@Composable
fun PictureRow(pictures: List<BodyImage>, index: Int) {
    val gallery = LocalGallery.current
    val colors = LocalReaderColors.current
    val picture = pictures[index]
    val address = picture.address(colors.isDark)
    var phase by remember(address) { mutableStateOf<ImagePhase>(ImagePhase.Loading) }
    var thumb by remember { mutableStateOf<LayoutCoordinates?>(null) }
    val corner = with(LocalDensity.current) { RowThumbCorner.toPx() }

    fun open() {
        val from = thumb?.takeIf { it.isAttached } ?: return
        gallery.viewer.open(pictures, picture.url, ImageSpot(from.wholeBounds(), corner))
    }

    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(TileCorner))
            .background(colors.Surf)
            .clickable { if (phase == ImagePhase.Failed) gallery.ledger.retry(address) else open() }
            .padding(8.dp),
    ) {
        GalleryImage(
            request = rememberThumbRequest(address, picture.shown),
            address = address,
            contentDescription = null,
            modifier = Modifier
                .size(width = 64.dp, height = 40.dp)
                .onGloballyPositioned { thumb = it }
                .clip(RoundedCornerShape(RowThumbCorner))
                .background(colors.Surf2),
            spinnerSize = 16.dp,
            onPhase = { phase = it },
        ) { Text("重试", fontSize = 11.sp, color = colors.T2) }
        Text(
            captionOf(picture, index),
            fontSize = 12.5.sp,
            lineHeight = 18.sp,
            color = colors.T2,
            maxLines = 2,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f),
        )
    }
}
