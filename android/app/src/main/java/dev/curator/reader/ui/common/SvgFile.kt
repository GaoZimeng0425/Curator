package dev.curator.reader.ui.common

import kotlin.math.sqrt

// 网上来的 SVG，画之前先看一遍：自己写了多大、画不画得起。全是纯函数，真正画在 SvgDrawing.kt。

/** 正文的 <img> 写明的显示大小（像素），没写的那边是 null */
data class ShownSize(val width: Double? = null, val height: Double? = null) {
    /** 两边各取大的：同一张图在正文里出现几次，有一处放大了看就算能看 */
    fun orLarger(other: ShownSize?): ShownSize =
        ShownSize(larger(width, other?.width), larger(height, other?.height))

    private fun larger(a: Double?, b: Double?) = listOfNotNull(a, b).maxOrNull()
}

/** SVG 自己写的大小（像素），没写的那边是 null */
internal data class SvgSize(val width: Double?, val height: Double?) {
    /** 任一边小于 48 就是徽章或图标，除非正文把它放大到了 48 以上；没写大小的算能看的图 */
    fun isPicture(shown: ShownSize?): Boolean {
        val enlarged = maxOf(1.0, times(shown?.width, width), times(shown?.height, height))
        return listOfNotNull(width, height).all { it * enlarged >= MIN_PICTURE_PX }
    }

    private fun times(shown: Double?, own: Double?) = if (shown == null || own == null) 1.0 else shown / own
}

/** 看过一遍、可以画的 SVG。[bytes] 一定带 viewBox，[canvasWidth] × [canvasHeight] 是它的画布 */
internal class SvgFile(
    val bytes: ByteArray,
    val size: SvgSize,
    val canvasWidth: Double,
    val canvasHeight: Double,
    /** 画出来的长边最多这么多像素 */
    val maxEdge: Int,
    /** 里面嵌的位图（data: 地址） */
    val embedded: List<String>,
)

/** 文件比它大就不画。嵌了字体和截图的 README 插图也就一两 MB */
internal const val MAX_SVG_BYTES = 5 shl 20

/** 画出来的长边最多这么多像素，和大图页的解码上限一致：一张最多占 64MB */
private const val MAX_EDGE_PX = 4096

/** 图层太多、要缩到比它还小才画得下的，不画 */
private const val MIN_EDGE_PX = 1024

/** 画布和同时开着的图层，加起来最多这么多像素（256MB） */
private const val MAX_SURFACE_PIXELS = 4.0 * MAX_EDGE_PX * MAX_EDGE_PX

/** 宽高和 viewBox 都没写时，浏览器按这个大小显示 */
private const val DEFAULT_WIDTH = 300.0
private const val DEFAULT_HEIGHT = 150.0

/** 读不懂、画不起的返回 null */
internal fun readSvg(bytes: ByteArray): SvgFile? {
    val text = expandShortEntities(String(bytes, Charsets.ISO_8859_1), MAX_SVG_BYTES) ?: return null
    val tags = svgTags(text) ?: return null
    val root = tags.firstOrNull()?.takeIf { it.name == "svg" && !it.isClosing } ?: return null
    val cost = costOf(text, tags) ?: return null

    val width = pixelsOf(root.attributes["width"])
    val height = pixelsOf(root.attributes["height"])
    val box = viewBoxOf(root.attributes["viewBox"])
    val (canvasWidth, canvasHeight) = box ?: Pair(width ?: DEFAULT_WIDTH, height ?: DEFAULT_HEIGHT)
    val maxEdge = maxEdgeFor(canvasWidth, canvasHeight, cost.layers) ?: return null
    val viewBox = if (box != null) "" else " viewBox=\"0 0 $canvasWidth $canvasHeight\""
    return SvgFile(
        bytes = StringBuilder(text).insert(root.nameEnd, viewBox).toString().toByteArray(Charsets.ISO_8859_1),
        size = sizeOf(width, height, box),
        canvasWidth = canvasWidth,
        canvasHeight = canvasHeight,
        maxEdge = maxEdge,
        embedded = tags.filter { it.name == "image" }.mapNotNull(SvgTag::href).filter { it.startsWith("data:") },
    )
}

private fun sizeOf(width: Double?, height: Double?, box: Pair<Double, Double>?): SvgSize {
    if (box == null || (width != null && height != null)) return SvgSize(width, height)
    val (boxWidth, boxHeight) = box
    return when {
        width != null -> SvgSize(width, width * boxHeight / boxWidth)
        height != null -> SvgSize(height * boxWidth / boxHeight, height)
        else -> SvgSize(boxWidth, boxHeight)
    }
}

/**
 * 长边最多画到多少像素。同时要开的图层每张都和画布一样大，层数多就把画布缩小，总量不超过 [MAX_SURFACE_PIXELS]；
 * 缩过了头、看不清的返回 null。只看文件自己，不看要多大：不能小图画得出来、点开大图又说不是图。
 */
internal fun maxEdgeFor(width: Double, height: Double, layers: Int): Int? {
    val ratio = minOf(width, height) / maxOf(width, height)
    val edge = sqrt(MAX_SURFACE_PIXELS / (ratio * (1 + layers)))
    return if (edge < MIN_EDGE_PX) null else minOf(edge, MAX_EDGE_PX.toDouble()).toInt()
}

/**
 * 画成多大：按 [targetWidth] × [targetHeight] 铺满（[fill]）或放进去，长边不超过 [maxEdge]。
 * 不封顶的话，又细又长的图铺满一个小格子，会要一张几百 MB 的位图。
 */
internal fun drawSize(
    width: Double, height: Double, targetWidth: Double, targetHeight: Double, fill: Boolean, maxEdge: Int,
): Pair<Int, Int> {
    val across = targetWidth / width
    val down = targetHeight / height
    val scale = minOf(if (fill) maxOf(across, down) else minOf(across, down), maxEdge / maxOf(width, height))
    return Pair((width * scale).toInt().coerceIn(1, maxEdge), (height * scale).toInt().coerceIn(1, maxEdge))
}

// MARK: 长度

private val LENGTH = Regex("""([0-9]+\.?[0-9]*(?:e[+-]?[0-9]+)?|\.[0-9]+)\s*(px|pt|pc|mm|cm|in)?""")

private val PIXELS_PER_UNIT = mapOf(
    "" to 1.0, "px" to 1.0, "pt" to 96 / 72.0, "pc" to 16.0, "mm" to 96 / 25.4, "cm" to 96 / 2.54, "in" to 96.0,
)

/** 百分比和 em 说不准实际多大，算没写 */
private fun pixelsOf(length: String?): Double? {
    val (number, unit) = LENGTH.matchEntire(length.orEmpty().trim().lowercase())?.destructured ?: return null
    return (number.toDouble() * PIXELS_PER_UNIT.getValue(unit)).takeIf { it > 0 && it.isFinite() }
}

/** viewBox 的宽和高 */
private fun viewBoxOf(box: String?): Pair<Double, Double>? {
    val numbers = box.orEmpty().split(' ', ',', '\t', '\n', '\r').filter { it.isNotEmpty() }.map { it.toDoubleOrNull() ?: return null }
    if (numbers.size != 4 || numbers.any { !it.isFinite() } || numbers[2] <= 0 || numbers[3] <= 0) return null
    return Pair(numbers[2], numbers[3])
}
