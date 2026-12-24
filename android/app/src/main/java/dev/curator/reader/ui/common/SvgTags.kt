package dev.curator.reader.ui.common

// 把 SVG 切成标签。不建 DOM，也不用正则去扫全文：嵌着位图的属性有几 MB 长，Android 的正则引擎会爆栈。
// 文字按 ISO-8859-1 读进来，一个字节一个字符；标签名和要看的属性都是 ASCII。

/** 一个标签，在 [text] 的 [start] 到 [end]（最后那个 > 的位置） */
internal class SvgTag(private val text: String, val start: Int, val end: Int) {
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
                val name = text.substring(at, equals).trim().takeLastWhile { !it.isWhitespace() }
                put(name, decodeCharacters(text.substring(open + 1, close)))
                at = close + 1
            }
        }
    }

    val href: String? get() = attributes["href"] ?: attributes["xlink:href"]
}

private val QUOTES = charArrayOf('"', '\'')
private val QUOTES_OR_END = charArrayOf('"', '\'', '>')

/** 所有标签；注释、CDATA、DOCTYPE 略过。有没收尾的返回 null */
internal fun svgTags(text: String): List<SvgTag>? {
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

// MARK: 实体

private val CHARACTER = Regex("&#(?:([0-9]{1,7})|[xX]([0-9a-fA-F]{1,6}));")

/** &#46; 这种按编号写的字符 */
private fun decodeCharacters(value: String): String = if ("&#" !in value) value else CHARACTER.replace(value) { match ->
    val (decimal, hex) = match.destructured
    val code = decimal.toIntOrNull() ?: hex.toInt(16)
    if (Character.isValidCodePoint(code)) String(Character.toChars(code)) else match.value
}

/** 值里带 &、引号、尖括号的，和长的，都不要：换进去只会多出普通的字，不会再展开，也不会多出标签 */
private val SHORT_ENTITY = Regex("""<!ENTITY\s+([\w.-]+)\s+(?:"([^"'<&]{0,200})"|'([^"'<&]{0,200})')\s*>""")

private const val MAX_DOCTYPE_LENGTH = 1 shl 16
private const val MAX_ENTITY_NAME_LENGTH = 64

/**
 * 老版 Illustrator 导出的文件，命名空间写成 xmlns:xlink="&ns_xlink;"，值在 DOCTYPE 里。
 * AndroidSVG 的实体关着，这里把短的先换好，只换一层。换完比 [limit] 长的返回 null。
 */
internal fun expandShortEntities(text: String, limit: Int): String? {
    val start = text.indexOf("<!DOCTYPE")
    val end = if (start < 0) -1 else doctypeEnd(text, start)
    if (end < 0) return text
    val values = SHORT_ENTITY.findAll(text.substring(start, minOf(end, start + MAX_DOCTYPE_LENGTH)))
        .associate { it.groupValues[1] to it.groupValues[2] + it.groupValues[3] }
    if (values.isEmpty()) return text

    val expanded = StringBuilder(text.length)
    var done = 0
    var at = text.indexOf('&', end)
    while (at >= 0) {
        val name = text.substring(at + 1, minOf(text.length, at + 1 + MAX_ENTITY_NAME_LENGTH)).substringBefore(';', "")
        values[name]?.let {
            expanded.append(text, done, at).append(it)
            done = at + name.length + 2
        }
        if (expanded.length > limit) return null
        at = text.indexOf('&', maxOf(at + 1, done))
    }
    return expanded.append(text, done, text.length).toString().takeIf { it.length <= limit }
}
