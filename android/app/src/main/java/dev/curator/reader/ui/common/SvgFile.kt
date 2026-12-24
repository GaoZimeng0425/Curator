package dev.curator.reader.ui.common

// 网上来的 SVG，画之前先看一遍：自己写了多大、画不画得完。全是纯函数，真正画在 SvgDrawing.kt。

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
    /** 里面嵌的位图（data: 地址） */
    val embedded: List<String>,
)

/** 套得比它深就不画：正常的几十层，画的时候每层都要递归 */
private const val MAX_DEPTH = 200

/** 要画的元素比它多就不画。引用几次算几次：几行 <use> 层层翻倍，能变成几十亿个 */
private const val MAX_WEIGHT = 200_000

/** 宽高和 viewBox 都没写时，浏览器按这个大小显示 */
private const val DEFAULT_WIDTH = 300.0
private const val DEFAULT_HEIGHT = 150.0

/** 读不懂、套得太深、画不完的返回 null */
internal fun readSvg(bytes: ByteArray): SvgFile? {
    // 一个字节对一个字符，位置和原文件对得上；标签名和要看的属性都是 ASCII
    val text = String(bytes, Charsets.ISO_8859_1)
    val tags = svgTags(text) ?: return null
    val root = tags.firstOrNull()?.takeIf { it.name == "svg" && !it.isClosing } ?: return null
    if (!isDrawable(tags)) return null

    val width = pixelsOf(root.attributes["width"])
    val height = pixelsOf(root.attributes["height"])
    val box = viewBoxOf(root.attributes["viewBox"])
    val (canvasWidth, canvasHeight) = box ?: Pair(width ?: DEFAULT_WIDTH, height ?: DEFAULT_HEIGHT)
    return SvgFile(
        bytes = if (box != null) bytes else bytes.insert(root.nameEnd, " viewBox=\"0 0 $canvasWidth $canvasHeight\""),
        size = sizeOf(width, height, box),
        canvasWidth = canvasWidth,
        canvasHeight = canvasHeight,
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

private fun ByteArray.insert(at: Int, text: String): ByteArray =
    copyOfRange(0, at) + text.toByteArray(Charsets.ISO_8859_1) + copyOfRange(at, size)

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

// MARK: 标签
// 不用正则：嵌着位图的属性有几 MB 长，Android 的正则引擎在这种长度上会爆栈。

/** 一个标签，在 [text] 的 [start] 到 [end]（最后那个 > 的位置） */
private class SvgTag(private val text: String, private val start: Int, private val end: Int) {
    val isClosing = text[start + 1] == '/'
    val isEmpty = text[end - 1] == '/'
    private val nameStart = if (isClosing) start + 2 else start + 1
    val nameEnd = (nameStart..end).first { text[it].isWhitespace() || text[it] == '>' || text[it] == '/' }

    /** 不带命名空间前缀 */
    val name = text.substring(nameStart, nameEnd).substringAfter(':')

    val attributes: Map<String, String> by lazy(LazyThreadSafetyMode.NONE) {
        buildMap {
            var at = nameEnd
            while (true) {
                val equals = text.indexOf('=', at).takeIf { it in at until end } ?: break
                val open = text.indexOfAny(QUOTES, equals).takeIf { it in equals until end } ?: break
                val close = text.indexOf(text[open], open + 1).takeIf { it in open until end } ?: break
                put(text.substring(at, equals).trim().takeLastWhile { !it.isWhitespace() }, text.substring(open + 1, close))
                at = close + 1
            }
        }
    }

    val href: String? get() = attributes["href"] ?: attributes["xlink:href"]
}

private val QUOTES = charArrayOf('"', '\'')
private val QUOTES_OR_END = charArrayOf('"', '\'', '>')

/** 所有标签；注释、CDATA、DOCTYPE 略过。有没收尾的返回 null */
private fun svgTags(text: String): List<SvgTag>? {
    val tags = ArrayList<SvgTag>()
    var at = text.indexOf('<')
    while (at >= 0) {
        val end = when {
            text.startsWith("<!--", at) -> text.indexOf("-->", at + 4)
            text.startsWith("<![CDATA[", at) -> text.indexOf("]]>", at)
            text.startsWith("<?", at) -> text.indexOf("?>", at)
            text.startsWith("<!", at) -> doctypeEnd(text, at)
            else -> tagEnd(text, at).also { if (it > at + 1) tags += SvgTag(text, at, it) }
        }
        if (end < 0) return null
        at = text.indexOf('<', end)
    }
    return tags
}

private fun tagEnd(text: String, start: Int): Int {
    var at = text.indexOfAny(QUOTES_OR_END, start)
    while (at >= 0 && text[at] != '>') {
        val close = text.indexOf(text[at], at + 1)
        at = if (close < 0) -1 else text.indexOfAny(QUOTES_OR_END, close + 1)
    }
    return at
}

private fun doctypeEnd(text: String, start: Int): Int {
    val end = text.indexOf('>', start)
    val inner = text.indexOf('[', start)
    return if (inner in start until end) text.indexOf('>', text.indexOf(']', inner).takeIf { it >= 0 } ?: return -1) else end
}

// MARK: 画不画得完

/** 这些标签的 href 会把指着的元素再画一遍 */
private val DRAWS_HREF = setOf("use", "pattern", "tref", "textPath")

private val URL_REFERENCE = Regex("""url\(\s*['"]?#([^)'"]+)""")

private class SvgNode(val references: List<String>) {
    val children = ArrayList<SvgNode>()
    var weight = UNKNOWN

    companion object {
        const val UNKNOWN = -1
    }
}

private fun isDrawable(tags: List<SvgTag>): Boolean {
    val byId = HashMap<String, SvgNode>()
    val top = SvgNode(emptyList())
    val open = arrayListOf(top)
    for (tag in tags) {
        if (tag.isClosing) {
            if (open.size > 1) open.removeAt(open.lastIndex)
            continue
        }
        val node = SvgNode(referencesOf(tag))
        tag.attributes["id"]?.let { byId.putIfAbsent(it, node) }
        open.last().children += node
        if (!tag.isEmpty) open += node
        if (open.size > MAX_DEPTH) return false
    }
    return weigh(top, byId, 0) < MAX_WEIGHT
}

private fun referencesOf(tag: SvgTag): List<String> {
    val drawn = tag.href?.takeIf { tag.name in DRAWS_HREF && it.startsWith("#") }?.drop(1)
    val painted = tag.attributes.values.filter { "url(" in it }.flatMap { URL_REFERENCE.findAll(it).map { found -> found.groupValues[1] } }
    return listOfNotNull(drawn) + painted
}

/** 画 [node] 要走多少个元素，到 [MAX_WEIGHT] 封顶。绕回自己、套得太深的直接算封顶 */
private fun weigh(node: SvgNode, byId: Map<String, SvgNode>, depth: Int): Int {
    if (node.weight != SvgNode.UNKNOWN) return node.weight
    if (depth > MAX_DEPTH) return MAX_WEIGHT
    // 还没算完就又走到这里，说明绕回来了
    node.weight = MAX_WEIGHT
    val inside = node.children.asSequence() + node.references.asSequence().mapNotNull(byId::get)
    var sum = 1
    for (next in inside) {
        sum += weigh(next, byId, depth + 1)
        if (sum >= MAX_WEIGHT) return MAX_WEIGHT
    }
    node.weight = sum
    return sum
}
