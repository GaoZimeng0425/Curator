package dev.curator.reader.ui.detail

// 正文里的 HTML 标记：只认「标签在哪、叫什么、带什么属性」，不建 DOM。
// 全程单向扫描、不用正则：正文可能有几百 KB，也可能是故意写坏的。

/** 一个标签；[start, end) 是它在所扫文字里的位置，属性名一律小写、值已解实体 */
internal class HtmlTag(
    val start: Int,
    val end: Int,
    val name: String,
    val isClosing: Boolean,
    val isSelfClosing: Boolean,
    private val attributes: Map<String, String>,
) {
    fun attribute(name: String): String? = attributes[name]

    fun movedTo(start: Int, end: Int) = HtmlTag(start, end, name, isClosing, isSelfClosing, attributes)
}

/** 成对的标签（<a>…</a>） */
internal class HtmlElement(val open: HtmlTag, val close: HtmlTag) {
    val start get() = open.start
    val end get() = close.end
}

/** 没有结束标签的元素：不参与配对 */
private val VOID_TAGS = setOf(
    "area", "base", "br", "col", "embed", "hr", "img", "input", "link", "meta", "param", "source", "track", "wbr",
)

/** 自己就能看见的元素：只剩这些以外的标签、又没有文字，就是空壳 */
private val VISIBLE_TAGS = setOf(
    "audio", "button", "canvas", "embed", "hr", "iframe", "img", "input", "math", "object", "progress", "select",
    "svg", "textarea", "video",
)

/** 一个标签最多读这么多属性：正常的不到十个，封顶是为了写坏的输入不拖慢解析 */
private const val MAX_ATTRIBUTES = 64

internal fun Char.isAsciiLetter(): Boolean = this in 'a'..'z' || this in 'A'..'Z'

internal fun Char.isAsciiDigit(): Boolean = this in '0'..'9'

private fun Char.isMarkupSpace(): Boolean = this == ' ' || this == '\t' || this == '\n' || this == '\r' || this == '\u000C'

// MARK: 读标签

/**
 * 从 [start]（必须是 '<'）读一个完整标签，读不成返回 null。
 * 单引号、双引号、无引号、大写都认；属性之间漏了空格也认（浏览器同样宽松）。
 */
internal fun readHtmlTag(text: String, start: Int, limit: Int = text.length): HtmlTag? {
    val isClosing = start + 1 < limit && text[start + 1] == '/'
    val nameStart = if (isClosing) start + 2 else start + 1
    if (nameStart >= limit || !text[nameStart].isAsciiLetter()) return null
    var i = nameStart
    while (i < limit && (text[i].isAsciiLetter() || text[i].isAsciiDigit() || text[i] == '-')) i++
    val name = text.substring(nameStart, i).lowercase()

    val attributes = LinkedHashMap<String, String>()
    var attributeCount = 0
    var isSelfClosing = false
    while (i < limit) {
        val c = text[i]
        when {
            c == '>' -> return HtmlTag(start, i + 1, name, isClosing, isSelfClosing, attributes)
            c.isMarkupSpace() -> i++
            c == '/' -> {
                isSelfClosing = i + 1 < limit && text[i + 1] == '>'
                i++
            }
            else -> {
                attributeCount++
                i = if (attributeCount > MAX_ATTRIBUTES) -1 else readAttribute(text, i, limit, attributes)
                if (i < 0) return null
            }
        }
    }
    return null
}

/** 读一个属性放进 [into]（重名以先写的为准），返回后面的位置；不像属性返回 -1 */
private fun readAttribute(text: String, start: Int, limit: Int, into: MutableMap<String, String>): Int {
    if (!text[start].isAsciiLetter() && text[start] !in "_:@") return -1
    var i = start
    while (i < limit && !text[i].isMarkupSpace() && text[i] !in "/>=") {
        if (text[i] in "\"'<") return -1
        i++
    }
    val name = text.substring(start, i).lowercase()
    var next = i
    while (next < limit && text[next].isMarkupSpace()) next++
    if (next >= limit || text[next] != '=') {
        into.putIfAbsent(name, "")
        return i
    }
    next++
    while (next < limit && text[next].isMarkupSpace()) next++
    if (next >= limit) return -1
    val quote = text[next]
    if (quote == '"' || quote == '\'') {
        val close = indexOfBefore(text, quote, next + 1, limit)
        if (close < 0) return -1
        into.putIfAbsent(name, decodeEntities(text.substring(next + 1, close)))
        return close + 1
    }
    var end = next
    while (end < limit && !text[end].isMarkupSpace() && text[end] != '>') {
        if (text[end] == '<') return -1
        end++
    }
    // <img src=a.png/>：收尾的斜杠不是地址的一部分
    if (end < limit && text[end] == '>' && end > next && text[end - 1] == '/') end--
    into.putIfAbsent(name, decodeEntities(text.substring(next, end)))
    return end
}

private fun indexOfBefore(text: String, char: Char, from: Int, limit: Int): Int {
    var i = from
    while (i < limit) {
        if (text[i] == char) return i
        i++
    }
    return -1
}

// MARK: 注释、声明

/** 注释、CDATA、声明、处理指令的结尾。记住「后面再没有结尾了」，免得一串 <!-- 每个都扫到底 */
internal class HtmlMarkup(private val text: String) {
    private val missing = HashSet<String>()

    /** [at] 处是这类标记时返回它后面的位置，不是或没写完返回 null */
    fun specialEnd(at: Int): Int? = when {
        text.startsWith("<!--", at) -> endAfter("-->", at + 4)
        text.startsWith("<![CDATA[", at) -> endAfter("]]>", at + 9)
        text.startsWith("<!", at) && at + 2 < text.length && text[at + 2].isAsciiLetter() -> endAfter(">", at + 2)
        text.startsWith("<?", at) -> endAfter("?>", at + 2)
        else -> null
    }

    private fun endAfter(close: String, from: Int): Int? {
        if (close in missing) return null
        val at = text.indexOf(close, from)
        if (at < 0) {
            missing += close
            return null
        }
        return at + close.length
    }
}

// MARK: HTML 块

/** HTML 块里的全部标签，按出现顺序；注释里的不算，没写完的注释一直算到末尾（浏览器同样如此） */
internal fun htmlTagsIn(text: String): List<HtmlTag> {
    val tags = ArrayList<HtmlTag>()
    val markup = HtmlMarkup(text)
    var i = text.indexOf('<')
    while (i >= 0) {
        val special = markup.specialEnd(i)
        if (special == null && text.startsWith("<!--", i)) break
        val tag = if (special == null) readHtmlTag(text, i) else null
        tag?.let { tags += it }
        i = text.indexOf('<', special ?: tag?.end ?: (i + 1))
    }
    return tags
}

/** 把开始和结束标签配成对；配不上的丢开。结果按开始位置排好 */
internal fun pairElements(tags: List<HtmlTag>): List<HtmlElement> {
    val elements = ArrayList<HtmlElement>()
    val stack = ArrayList<HtmlTag>()
    val openCount = HashMap<String, Int>()
    for (tag in tags) {
        if (tag.name in VOID_TAGS || tag.isSelfClosing) continue
        if (!tag.isClosing) {
            stack += tag
            openCount[tag.name] = (openCount[tag.name] ?: 0) + 1
            continue
        }
        // 先看有没有同名的开着：没有就别把栈清空
        if ((openCount[tag.name] ?: 0) == 0) continue
        while (stack.isNotEmpty()) {
            val open = stack.removeAt(stack.lastIndex)
            openCount[open.name] = (openCount[open.name] ?: 1) - 1
            if (open.name == tag.name) {
                elements += HtmlElement(open, tag)
                break
            }
        }
    }
    return elements.sortedBy { it.start }
}

/** 去掉标签和注释、解开实体之后的文字 */
internal fun htmlPlainText(text: String): String {
    val markup = HtmlMarkup(text)
    val out = StringBuilder()
    var i = 0
    while (i < text.length) {
        val special = if (text[i] == '<') markup.specialEnd(i) else null
        val tag = if (text[i] == '<' && special == null) readHtmlTag(text, i) else null
        if (special == null && tag == null) out.append(text[i])
        // <br>、<div> 隔开前后文字；<b>、<a> 不隔
        if (tag != null && (tag.name == "br" || tag.name in HTML_BLOCK_TAGS)) out.append(' ')
        i = special ?: tag?.end ?: (i + 1)
    }
    return collapseSpaces(decodeEntities(out.toString()))
}

/** 只有空白、注释和空壳标签（<p align="center"></p>、<br>）：画出来什么都没有 */
internal fun isEmptyMarkup(text: String): Boolean {
    val markup = HtmlMarkup(text)
    var i = 0
    while (i < text.length) {
        val c = text[i]
        when {
            c.isWhitespace() -> i++
            c == '<' -> {
                val special = markup.specialEnd(i)
                val tag = if (special == null) readHtmlTag(text, i) else null
                if (tag != null && tag.name in VISIBLE_TAGS) return false
                i = special ?: tag?.end ?: return false
            }
            c == '&' -> {
                val entity = entityAt(text, i) ?: return false
                if (entity.value.any { !it.isWhitespace() }) return false
                i = entity.end
            }
            else -> return false
        }
    }
    return true
}

// MARK: 实体与空白

private val NAMED_ENTITIES = mapOf(
    "amp" to "&", "lt" to "<", "gt" to ">", "quot" to "\"", "apos" to "'",
    "nbsp" to "\u00A0", "ensp" to "\u2002", "emsp" to "\u2003", "thinsp" to "\u2009",
    "middot" to "·", "bull" to "•", "hellip" to "…", "mdash" to "—", "ndash" to "–",
    "lsquo" to "‘", "rsquo" to "’", "ldquo" to "“", "rdquo" to "”", "times" to "×", "rarr" to "→",
    "copy" to "©", "reg" to "®", "trade" to "™",
)

private const val MAX_ENTITY_LENGTH = 10

private class Entity(val value: String, val end: Int)

private fun entityAt(text: String, at: Int): Entity? {
    val close = indexOfBefore(text, ';', at + 1, minOf(text.length, at + 2 + MAX_ENTITY_LENGTH))
    if (close < 0) return null
    val name = text.substring(at + 1, close)
    val value = if (name.startsWith("#")) numericEntity(name.drop(1)) else NAMED_ENTITIES[name]
    return value?.let { Entity(it, close + 1) }
}

private fun numericEntity(digits: String): String? {
    val code = if (digits.startsWith("x", ignoreCase = true)) digits.drop(1).toIntOrNull(16) else digits.toIntOrNull()
    return code?.takeIf { it > 0 && Character.isValidCodePoint(it) }?.let { String(Character.toChars(it)) }
}

/** 解常见实体；不认识的原样留着（地址里的 &copy=1 之类没有分号，不会误伤） */
internal fun decodeEntities(text: String): String {
    if ('&' !in text) return text
    val out = StringBuilder(text.length)
    var i = 0
    while (i < text.length) {
        val entity = if (text[i] == '&') entityAt(text, i) else null
        if (entity == null) out.append(text[i]) else out.append(entity.value)
        i = entity?.end ?: (i + 1)
    }
    return out.toString()
}

/** 连续空白并成一个空格，去掉头尾 */
internal fun collapseSpaces(text: String): String {
    val out = StringBuilder(text.length)
    for (c in text) {
        if (!c.isWhitespace()) out.append(c) else if (out.isNotEmpty() && out.last() != ' ') out.append(' ')
    }
    return out.trimEnd().toString()
}
