package dev.curator.reader.ui.detail

// 正文里的 HTML：只切成标签和文字，不建 DOM。正则都用占有量词，写坏的标签不会来回试。

private val TAG = Regex(
    """<!--[\s\S]*?(?:-->|\z)|<(/?)([a-zA-Z][a-zA-Z0-9-]*)((?:[^"'<>]++|"[^"]*+"|'[^']*+')*+)>""",
)

private val ATTRIBUTE = Regex("""([^\s"'<>/=]+)(?:\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'<>]+)))?""")

private val ENTITY = Regex("&(?:#([0-9]{1,7})|#[xX]([0-9a-fA-F]{1,6})|([a-zA-Z]{2,6}));")

private val NAMED_ENTITIES = mapOf(
    "amp" to "&", "lt" to "<", "gt" to ">", "quot" to "\"", "apos" to "'", "nbsp" to "\u00A0",
    "ensp" to "\u2002", "emsp" to "\u2003", "middot" to "·", "bull" to "•", "copy" to "©",
)

/** 一个标签，或标签之间的一段文字（[name] 为空）；标签名一律小写 */
internal class HtmlToken(
    val literal: String,
    val name: String = "",
    val isClosing: Boolean = false,
    private val attributes: String = "",
) {
    val isText get() = name.isEmpty()

    /** 画出来看得见：HTML 块由 fromHtml 渲染，只有文字会显示 */
    val isShown: Boolean = isText && decodeEntities(literal).isNotBlank()

    /** 单引号、双引号、不写引号都认；重名以先写的为准 */
    fun attribute(name: String): String? =
        ATTRIBUTE.findAll(attributes.removeSuffix("/")).map { it.groupValues }
            .firstOrNull { it[1].equals(name, ignoreCase = true) }
            ?.let { decodeEntities(it.drop(2).joinToString("")) }
}

/** 按顺序切开；注释不显示，直接略过 */
internal fun htmlTokens(html: String): List<HtmlToken> = buildList {
    var at = 0
    for (match in TAG.findAll(html)) {
        if (match.range.first > at) add(HtmlToken(html.substring(at, match.range.first)))
        at = match.range.last + 1
        val (slash, name, attributes) = match.destructured
        if (name.isNotEmpty()) add(HtmlToken(match.value, name.lowercase(), slash.isNotEmpty(), attributes))
    }
    if (at < html.length) add(HtmlToken(html.substring(at)))
}

/** 接上一截；刚好凑成空壳（<a …></a>）就整对去掉 */
internal fun MutableList<HtmlToken>.append(token: HtmlToken) {
    val last = indexOfLast { !it.isText || it.isShown }
    val isShell = token.isClosing && last >= 0 && this[last].name == token.name && !this[last].isClosing
    if (isShell) subList(last, size).clear() else add(token)
}

/** 拼回 HTML，头尾的 <br> 不要；没有文字可显示时返回 null */
internal fun htmlOf(tokens: List<HtmlToken>): String? {
    val first = tokens.indexOfFirst { it.isShown }
    val last = tokens.indexOfLast { it.isShown }
    if (first < 0) return null
    return tokens.filterIndexed { i, token -> token.name != "br" || i in first..last }.joinToString("") { it.literal }.trim()
}

internal fun escapeHtml(text: String): String = text.replace("&", "&amp;").replace("<", "&lt;").replace("\"", "&quot;")

internal fun decodeEntities(text: String): String = if ('&' !in text) text else ENTITY.replace(text) { match ->
    val (decimal, hex, name) = match.destructured
    val code = decimal.toIntOrNull() ?: hex.toIntOrNull(16)
    when {
        code == null -> NAMED_ENTITIES[name]
        code > 0 && Character.isValidCodePoint(code) -> String(Character.toChars(code))
        else -> null
    } ?: match.value
}

private val SPACES = Regex("""\s+""")

internal fun collapseSpaces(text: String): String = SPACES.replace(text, " ").trim()
