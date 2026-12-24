package dev.curator.reader.ui.gallery

import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.coerceIn
import androidx.compose.ui.unit.dp
import dev.curator.reader.ui.detail.BodyContent
import dev.curator.reader.ui.detail.BodyImage
import dev.curator.reader.ui.detail.BodySegment
import okhttp3.HttpUrl.Companion.toHttpUrlOrNull

// 详情里的图：有哪些、排第几、画多大。全是纯函数。
// 一张图的身份是它的 url；是不是同一张，看当前主题实际显示的地址（address）。

/** 这个主题下取哪个地址：正文分别给了深浅两张时各用各的 */
fun BodyImage.address(isDark: Boolean): String = darkUrl?.takeIf { isDark } ?: url

/** 这个主题下显示出来是同一个地址的只留第一张。浅色时不同的两张，深色时可能是同一张 */
fun List<BodyImage>.oncePerAddress(isDark: Boolean): List<BodyImage> = distinctBy { it.address(isDark) }

/** 封面在前，正文图按出现顺序，显示的同一张只出现一次；封面也在正文里时，图注和链接用正文的 */
fun galleryOf(cover: String?, body: List<BodyImage>, isDark: Boolean): List<BodyImage> {
    val address = cover?.takeIf { it.isNotBlank() }?.let { it.toHttpUrlOrNull()?.toString() ?: it }
    val first = address?.let { url ->
        body.firstOrNull { it.url == url || it.address(isDark) == url } ?: BodyImage(url)
    }
    return (listOfNotNull(first) + body).oncePerAddress(isDark)
}

/** 正文这一处的图在 [pictures] 里排第几；已经当徽章去掉的是 null，那一行不出 */
fun BodyContent.placeOf(segment: BodySegment.Image, pictures: List<BodyImage>, isDark: Boolean): Int? {
    val address = images[segment.index].address(isDark)
    return pictures.indexOfFirst { it.address(isDark) == address }.takeIf { it >= 0 }
}

/** 图注；没有就写第几张，[index] 从 0 起，和大图页的页码对得上 */
fun captionOf(image: BodyImage, index: Int): String = image.caption ?: "第 ${index + 1} 张图"

/**
 * 原来停在 [key]，去掉几张之后该停在 [kept] 的第几张。那张还在就跟着它走；
 * 它自己被去掉了，停在后面最近的一张，后面没有就停在最后一张。一张不剩返回 -1。
 */
fun indexAfterDrop(key: String?, all: List<BodyImage>, kept: List<BodyImage>): Int {
    val index = kept.indexOfFirst { it.url == key }
    if (index >= 0) return index
    val before = all.map { it.url }.takeWhile { it != key }.toSet()
    return kept.count { it.url in before }.coerceAtMost(kept.lastIndex)
}

// MARK: 尺寸

/** 图还没加载出来、不知道比例时按它占位 */
const val PLACEHOLDER_RATIO = 16f / 9f

/** 宽高比小于它算竖图 */
private const val PORTRAIT_RATIO = 0.7f

/** 图条多高：竖图过半就加高。[ratios] 是每张的宽高比，还不知道的是 null */
fun stripHeight(ratios: List<Float?>): Dp {
    val portraits = ratios.count { it != null && it < PORTRAIT_RATIO }
    return if (portraits * 2 > ratios.size) 268.dp else 176.dp
}

/** 图条里一张多宽：按比例，夹在 96 到 336dp 之间，超出的部分裁掉 */
fun stripWidth(ratio: Float?, height: Dp): Dp = (height * (ratio ?: PLACEHOLDER_RATIO)).coerceIn(96.dp, 336.dp)

/** 只有一张图时多大：按原比例占满一行，太高就按高度收窄 */
fun singleSize(ratio: Float?, maxWidth: Dp, maxHeight: Dp): DpSize {
    val shape = ratio ?: PLACEHOLDER_RATIO
    val width = minOf(maxWidth, maxHeight * shape)
    return DpSize(width, width / shape)
}

// MARK: 滚动

/** 要让一块 [height] 高的内容露出来，该滚到哪。[top] 是它现在离可视区上缘多远；已经全在屏上就不动 */
fun scrollToShow(top: Int, height: Int, scroll: Int, viewport: Int, margin: Int): Int =
    if (top >= 0 && top + height <= viewport) scroll else (scroll + top - margin).coerceAtLeast(0)

/** 横向列表里让一项停在正中的滚动偏移（LazyListState.scrollToItem 的 scrollOffset）；[padding] 是列表开头的留白 */
fun centeringOffset(viewport: Int, item: Int, padding: Int): Int = padding + item / 2 - viewport / 2
