package dev.curator.reader.ui.gallery

import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.remember
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.toSize
import dev.curator.reader.ui.detail.BodyImage

/** 图条和单张图的圆角 */
internal val TileCorner = 12.dp

/** 收回时把图条滚回来，停在离上缘这么远 */
private val HomeMargin = 120.dp

/** 没被裁过的位置：图条里露出半张的，也按整张算 */
internal fun LayoutCoordinates.wholeBounds(): Rect = Rect(positionInRoot(), size.toSize())

/** 图条里每张图在哪。大图从那里长出来，收回时落回去，不在屏上就先滚过去 */
class GalleryHome internal constructor(
    private val viewer: ImageViewerState,
    /** 整个详情页的滚动 */
    private val page: ScrollState,
    val strip: LazyListState,
    private val corner: Float,
    private val margin: Int,
) : ImageHome {
    internal var pictures: List<BodyImage> = emptyList()

    /** 详情页看得见的那一块 */
    internal var viewport: LayoutCoordinates? = null

    /** 整条图条，或单张图所在的一行 */
    internal var row: LayoutCoordinates? = null

    private val tiles = HashMap<String, LayoutCoordinates>()

    internal fun place(key: String, tile: LayoutCoordinates) {
        tiles[key] = tile
    }

    internal fun forget(key: String) {
        tiles.remove(key)
    }

    /** 点了图条里的 [key] */
    internal fun open(key: String) {
        spotOf(key)?.let { viewer.open(pictures, key, it) }
    }

    override suspend fun find(key: String): ImageSpot? {
        val index = pictures.indexOfFirst { it.url == key }
        val frame = viewport?.takeIf { it.isAttached }?.wholeBounds()
        if (index < 0 || frame == null) return null
        spotOf(key)?.takeIf { it.bounds.isInside(frame) }?.let { return it }
        val top = row?.takeIf { it.isAttached }?.wholeBounds() ?: return null
        page.scrollTo(
            scrollToShow((top.top - frame.top).toInt(), top.height.toInt(), page.value, frame.height.toInt(), margin),
        )
        if (pictures.size > 1) strip.centerOn(index)
        // 滚完要等一帧排好版，位置才是新的
        repeat(2) { withFrameNanos { } }
        return spotOf(key)
    }

    private fun spotOf(key: String): ImageSpot? =
        tiles[key]?.takeIf { it.isAttached }?.let { ImageSpot(it.wholeBounds(), corner) }
}

private fun Rect.isInside(frame: Rect): Boolean =
    left >= frame.left && right <= frame.right && top >= frame.top && bottom <= frame.bottom

/** 让第 [index] 张停在正中；到头了就靠边 */
private suspend fun LazyListState.centerOn(index: Int) {
    scrollToItem(index)
    val item = layoutInfo.visibleItemsInfo.firstOrNull { it.index == index } ?: return
    scrollToItem(index, centeringOffset(layoutInfo.viewportSize.width, item.size, layoutInfo.beforeContentPadding))
}

/** 这个详情页的图条，登记给大图页，收回时好落回来。[page] 是整页的滚动 */
@Composable
fun rememberGalleryHome(pictures: List<BodyImage>, page: ScrollState): GalleryHome {
    val viewer = LocalGallery.current.viewer
    val density = LocalDensity.current
    val strip = rememberLazyListState()
    val home = remember(viewer, page, strip, density) {
        with(density) { GalleryHome(viewer, page, strip, TileCorner.toPx(), HomeMargin.roundToPx()) }
    }
    SideEffect { home.pictures = pictures }
    DisposableEffect(home) {
        viewer.home = home
        onDispose { if (viewer.home === home) viewer.home = null }
    }
    return home
}
