package dev.curator.reader.ui.detail

// 段落、标题、单元格里的行内写法：图片、链接、强调、行内代码、HTML 标签各在哪一段。
// 只求位置，不建语法树；一遍扫完，不回溯。

/** 一处行内写法：[start, end) 是整段，[innerStart, innerEnd) 是去掉外壳后的内容 */
internal class InlineSpan(
    val start: Int,
    val end: Int,
    val innerStart: Int,
    val innerEnd: Int,
    /** 链接和图片的地址（转义和实体已解开）；强调和代码没有 */
    val destination: String = "",
)

internal class InlineScan(
    val images: List<InlineSpan>,
    val links: List<InlineSpan>,
    val emphases: List<InlineSpan>,
    val codes: List<InlineSpan>,
    val tags: List<HtmlTag>,
)

internal fun scanInlines(text: String, from: Int, definitions: Map<String, LinkDefinition>): InlineScan =
    InlineScanner(text, from, definitions).scan()

private const val MAX_LABEL_LENGTH = 999
private const val MAX_PAREN_DEPTH = 32

private class InlineScanner(
    private val text: String,
    private val from: Int,
    private val definitions: Map<String, LinkDefinition>,
) {
    private class Bracket(val start: Int, val isImage: Boolean) {
        val innerStart get() = if (isImage) start + 2 else start + 1

        /** 里面还套着方括号：不能当引用标签用 */
        var hasInner = false
    }

    private class Target(val destination: String, val end: Int)

    private val images = ArrayList<InlineSpan>()
    private val links = ArrayList<InlineSpan>()
    private val codes = ArrayList<InlineSpan>()
    private val tags = ArrayList<HtmlTag>()
    private val runs = ArrayList<DelimiterRun>()
    private val brackets = ArrayList<Bracket>()

    /** 链接里不能再套链接：配成一个之后，外层还开着的 [ 都作废。下标小于它的就是作废的 */
    private var deadBrackets = 0
    private val markup = HtmlMarkup(text)
    private val backticks by lazy { BacktickRuns(text, from) }

    fun scan(): InlineScan {
        var i = from
        while (i < text.length) {
            i = when (text[i]) {
                '\\' -> i + 2
                '`' -> readCode(i)
                '<' -> readAngle(i)
                '!' -> if (i + 1 < text.length && text[i + 1] == '[') openBracket(i, isImage = true) else i + 1
                '[' -> openBracket(i, isImage = false)
                ']' -> closeBracket(i)
                '*', '_', '~' -> readDelimiters(i)
                else -> i + 1
            }
        }
        return InlineScan(images, links, matchDelimiters(runs), codes, tags)
    }

    private fun readCode(at: Int): Int {
        var end = at
        while (end < text.length && text[end] == '`') end++
        val length = end - at
        val close = backticks.nextOfLength(length, end) ?: return end
        codes += InlineSpan(at, close + length, end, close)
        return close + length
    }

    private fun readAngle(at: Int): Int {
        val tag = readHtmlTag(text, at)
        if (tag != null) {
            tags += tag
            return tag.end
        }
        return markup.specialEnd(at) ?: autolinkEnd(at) ?: (at + 1)
    }

    /** <https://…>、<a@b.c>：整段跳过，里面的下划线之类不算标记 */
    private fun autolinkEnd(at: Int): Int? {
        var i = at + 1
        while (i < text.length && text[i] > ' ' && text[i] != '<' && text[i] != '>') i++
        if (i >= text.length || text[i] != '>') return null
        val content = text.substring(at + 1, i)
        return if (schemeOf(content) != null || '@' in content) i + 1 else null
    }

    private fun readDelimiters(at: Int): Int {
        var end = at
        while (end < text.length && text[end] == text[at]) end++
        runs += DelimiterRun.of(text, at, end)
        return end
    }

    // MARK: 方括号

    private fun openBracket(at: Int, isImage: Boolean): Int {
        brackets.lastOrNull()?.hasInner = true
        val bracket = Bracket(at, isImage)
        brackets += bracket
        return bracket.innerStart
    }

    private fun closeBracket(at: Int): Int {
        val open = brackets.removeLastOrNull() ?: return at + 1
        val isDead = !open.isImage && brackets.size < deadBrackets
        deadBrackets = minOf(deadBrackets, brackets.size)
        if (isDead) return at + 1
        val target = inlineTarget(at + 1) ?: referenceTarget(open, at) ?: return at + 1
        val span = InlineSpan(open.start, target.end, open.innerStart, at, target.destination)
        if (open.isImage) {
            // 图片说明里的写法只是说明文字，不再单算
            images.removeTrailing { it.start > open.start }
            links.removeTrailing { it.start > open.start }
            tags.removeTrailing { it.start > open.start }
            runs.removeTrailing { it.start > open.start }
            images += span
        } else {
            links += span
            deadBrackets = brackets.size
        }
        return target.end
    }

    private inline fun <T> ArrayList<T>.removeTrailing(isInside: (T) -> Boolean) {
        while (isNotEmpty() && isInside(last())) removeAt(lastIndex)
    }

    /** (地址 "标题") */
    private fun inlineTarget(at: Int): Target? {
        if (at >= text.length || text[at] != '(') return null
        var i = skipSpaces(text, at + 1)
        if (i < text.length && text[i] == ')') return Target("", i + 1)
        val destination = readDestination(text, i) ?: return null
        i = skipSpaces(text, destination.end)
        if (i > destination.end && i < text.length && text[i] in "\"'(") {
            i = skipSpaces(text, readTitleEnd(text, i) ?: return null)
        }
        return if (i < text.length && text[i] == ')') Target(destination.value, i + 1) else null
    }

    /** [文字][标签]、[标签][]、[标签] */
    private fun referenceTarget(open: Bracket, close: Int): Target? {
        if (definitions.isEmpty()) return null
        val after = close + 1
        val label = if (after < text.length && text[after] == '[') readLabelEnd(text, after) else null
        val hasOwnLabel = label != null && label > after + 2
        if (!hasOwnLabel && (open.hasInner || close - open.innerStart > MAX_LABEL_LENGTH)) return null
        val name = if (hasOwnLabel) text.substring(after + 1, label - 1) else text.substring(open.innerStart, close)
        val definition = definitions[normalizeLabel(name)] ?: return null
        return Target(definition.destination, label ?: after)
    }
}

// MARK: 链接定义与地址

internal class DefinitionMatch(val label: String, val destination: String, val end: Int)

/** 从 [from] 读一条「[标签]: 地址 "标题"」；[DefinitionMatch.end] 停在行尾（不含换行） */
internal fun readLinkDefinition(text: String, from: Int): DefinitionMatch? {
    var i = from
    while (i < text.length && text[i] == ' ') i++
    if (i >= text.length || text[i] != '[') return null
    val labelEnd = readLabelEnd(text, i) ?: return null
    val label = text.substring(i + 1, labelEnd - 1)
    if (label.isBlank() || labelEnd >= text.length || text[labelEnd] != ':') return null
    val destination = readDestination(text, skipSpaces(text, labelEnd + 1)) ?: return null

    val titleStart = skipSpaces(text, destination.end)
    if (titleStart > destination.end && titleStart < text.length && text[titleStart] in "\"'(") {
        val end = readTitleEnd(text, titleStart)?.let { lineEndIfBlank(text, it) }
        if (end != null) return DefinitionMatch(label, destination.value, end)
    }
    // 没有标题，或下一行那段引号不是标题：地址后面必须就是行尾
    return lineEndIfBlank(text, destination.end)?.let { DefinitionMatch(label, destination.value, it) }
}

private fun lineEndIfBlank(text: String, from: Int): Int? {
    var i = from
    while (i < text.length && (text[i] == ' ' || text[i] == '\t')) i++
    return i.takeIf { it == text.length || text[it] == '\n' }
}

/** [at] 处是 [：返回配对的 ] 后面的位置；标签里不能再有没转义的方括号 */
private fun readLabelEnd(text: String, at: Int): Int? {
    val limit = minOf(text.length, at + 2 + MAX_LABEL_LENGTH)
    var i = at + 1
    while (i < limit) {
        when (text[i]) {
            '\\' -> i++
            '[' -> return null
            ']' -> return i + 1
        }
        i++
    }
    return null
}

/** 标签比较不分大小写，连续空白算一个 */
internal fun normalizeLabel(label: String): String = collapseSpaces(label).lowercase()

private class Destination(val value: String, val end: Int)

private fun readDestination(text: String, at: Int): Destination? {
    if (at >= text.length) return null
    var i = at
    if (text[at] == '<') {
        i++
        while (i < text.length && text[i] != '>') {
            if (text[i] == '<' || text[i] == '\n') return null
            i += if (text[i] == '\\') 2 else 1
        }
        return if (i < text.length) Destination(unescapeMarkdown(text.substring(at + 1, i)), i + 1) else null
    }
    var depth = 0
    while (i < text.length && text[i] > ' ') {
        when (text[i]) {
            '\\' -> if (i + 1 < text.length && isAsciiPunctuation(text[i + 1])) i++
            '(' -> if (++depth > MAX_PAREN_DEPTH) return null
            ')' -> if (--depth < 0) break
        }
        i++
    }
    return if (i > at && depth <= 0) Destination(unescapeMarkdown(text.substring(at, i)), i) else null
}

private fun readTitleEnd(text: String, at: Int): Int? {
    val close = if (text[at] == '(') ')' else text[at]
    var i = at + 1
    while (i < text.length) {
        when (text[i]) {
            close -> return i + 1
            '\\' -> i++
            '(' -> if (close == ')') return null
        }
        i++
    }
    return null
}

private fun skipSpaces(text: String, from: Int): Int {
    var i = from
    while (i < text.length && (text[i] == ' ' || text[i] == '\t' || text[i] == '\n')) i++
    return i
}

internal fun isAsciiPunctuation(c: Char): Boolean = c in '!'..'/' || c in ':'..'@' || c in '['..'`' || c in '{'..'~'

/** 去掉反斜杠转义、解开实体 */
private fun unescapeMarkdown(text: String): String {
    if ('\\' !in text) return decodeEntities(text)
    val out = StringBuilder(text.length)
    var i = 0
    while (i < text.length) {
        if (text[i] == '\\' && i + 1 < text.length && isAsciiPunctuation(text[i + 1])) i++
        out.append(text[i])
        i++
    }
    return decodeEntities(out.toString())
}

// MARK: 行内代码

/** 按长度记下每一串反引号的位置：找收尾时直接查，不必每次扫到底 */
private class BacktickRuns(text: String, from: Int) {
    private val startsByLength = HashMap<Int, ArrayDeque<Int>>()

    init {
        var i = text.indexOf('`', from)
        while (i >= 0) {
            var end = i
            while (end < text.length && text[end] == '`') end++
            startsByLength.getOrPut(end - i) { ArrayDeque() }.addLast(i)
            i = text.indexOf('`', end)
        }
    }

    /** [from] 只会越来越大，用过的直接丢掉 */
    fun nextOfLength(length: Int, from: Int): Int? {
        val starts = startsByLength[length] ?: return null
        while (starts.isNotEmpty() && starts.first() < from) starts.removeFirst()
        return starts.firstOrNull()
    }
}

// MARK: 强调

/** 一串 *、_ 或 ~；[canOpen] / [canClose] 按 CommonMark 的左右邻接规则 */
private class DelimiterRun(val char: Char, val start: Int, val end: Int, val canOpen: Boolean, val canClose: Boolean) {
    /** 还没配掉的部分是 [closeStart, openEnd)：当开头时从右边往里用，当收尾时从左边往里用 */
    var openEnd = end
    var closeStart = start

    companion object {
        fun of(text: String, start: Int, end: Int): DelimiterRun {
            val before = if (start == 0) ' ' else text[start - 1]
            val after = if (end == text.length) ' ' else text[end]
            val isLeft = !after.isWhitespace() && (!isPunctuation(after) || before.isWhitespace() || isPunctuation(before))
            val isRight = !before.isWhitespace() && (!isPunctuation(before) || after.isWhitespace() || isPunctuation(after))
            val isWordBound = text[start] == '_'
            return DelimiterRun(
                char = text[start],
                start = start,
                end = end,
                canOpen = isLeft && (!isWordBound || !isRight || isPunctuation(before)),
                canClose = isRight && (!isWordBound || !isLeft || isPunctuation(after)),
            )
        }

        private fun isPunctuation(c: Char): Boolean = isAsciiPunctuation(c) || when (c.category) {
            CharCategory.CONNECTOR_PUNCTUATION, CharCategory.DASH_PUNCTUATION, CharCategory.START_PUNCTUATION,
            CharCategory.END_PUNCTUATION, CharCategory.INITIAL_QUOTE_PUNCTUATION, CharCategory.FINAL_QUOTE_PUNCTUATION,
            CharCategory.OTHER_PUNCTUATION,
            -> true
            else -> false
        }
    }
}

/** 给强调标记配对。只为知道哪几段不能从中间切开，省去了 CommonMark 里「三的倍数」那条细则 */
private fun matchDelimiters(runs: List<DelimiterRun>): List<InlineSpan> {
    val spans = ArrayList<InlineSpan>()
    val openers = HashMap<Char, ArrayList<DelimiterRun>>()
    for (run in runs) {
        val stack = openers.getOrPut(run.char) { ArrayList() }
        while (run.canClose && run.closeStart < run.end && stack.isNotEmpty()) {
            val open = stack.last()
            val used = if (open.openEnd - open.closeStart >= 2 && run.end - run.closeStart >= 2) 2 else 1
            spans += InlineSpan(open.openEnd - used, run.closeStart + used, open.openEnd, run.closeStart)
            open.openEnd -= used
            run.closeStart += used
            if (open.openEnd == open.closeStart) stack.removeAt(stack.lastIndex)
            // 被这一对跨过去的其他开头不再有效
            for (other in openers.values) while (other.isNotEmpty() && other.last().start > open.start) other.removeAt(other.lastIndex)
        }
        if (run.canOpen && run.closeStart < run.end) stack += run
    }
    return spans
}

// MARK: 纯文字

/** 去掉行内标记后的文字：链接只留文字，图片整个不要，标签去掉，转义和实体解开 */
internal fun inlinePlainText(text: String, from: Int, definitions: Map<String, LinkDefinition>): String {
    val scan = scanInlines(text, from, definitions)
    // [起, 止) 都要跳过；按起点排好后一遍走完
    val skipped = ArrayList<IntRange>()
    scan.images.forEach { skipped += it.start until it.end }
    scan.tags.forEach { skipped += it.start until it.end }
    (scan.links + scan.emphases + scan.codes).forEach {
        skipped += it.start until it.innerStart
        skipped += it.innerEnd until it.end
    }
    val out = StringBuilder()
    var i = from
    for (range in skipped.sortedBy { it.first }) {
        if (range.first > i) out.append(text, i, range.first)
        i = maxOf(i, range.last + 1)
    }
    if (i < text.length) out.append(text, i, text.length)
    return collapseSpaces(unescapeMarkdown(out.toString()))
}
