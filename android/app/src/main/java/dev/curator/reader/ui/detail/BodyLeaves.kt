package dev.curator.reader.ui.detail

import java.util.TreeMap

// 一个叶子（段落、标题、HTML 块、单元格）里有哪些图，以及把它们拿走之后原文要怎么改。

/** 对原文的一处改动：[start, end) 换成 [replacement] */
internal class Edit(val start: Int, val end: Int, val replacement: String)

internal class SourceRange(val start: Int, val end: Int)

/** 一张图在原文里的位置（取走的那一段的开头） */
internal class PlacedImage(val at: Int, val image: BodyImage)

internal class LeafFindings(
    val images: List<PlacedImage>,
    /** 按位置排好、互不重叠 */
    val edits: List<Edit>,
    /** 不能从中间切开的段（强调、带文字的链接、HTML 表格…），互不重叠 */
    val atoms: List<SourceRange>,
    /** HTML 块里成对的标签：切开时要在前一半补上结束、后一半补上开头 */
    val elements: List<SourceElement>,
    /** 可能跨过空行、和别的块配对的标签：HTML 容器和 <a>；位置已换成原文位置 */
    val crossingTags: List<HtmlTag>,
)

/** [opening] 是开始标签的原文 */
internal class SourceElement(val start: Int, val end: Int, val opening: String, val name: String)

/** 里面的图要整体挪到后面去的 HTML 容器 */
internal val HTML_CONTAINERS = setOf("table", "ul", "ol", "dl", "blockquote")
private val HTML_HEADINGS = setOf("h1", "h2", "h3", "h4", "h5", "h6")
private val HTML_CODE = setOf("pre", "code", "samp", "script", "style", "textarea")

/** 写明的宽或高小于它就是图标 */
private const val MIN_IMAGE_SIZE = 48.0

/** 列表项只剩一个符号时的占位：真空了会变成别的结构（下一段掉出列表，或和上一行合成标题） */
private const val PLACEHOLDER = "\u00A0"

/** 按原文顺序逐个分析叶子；[heading] 随之往下走，是「上方最近的标题」 */
internal class LeafAnalyzer(private val urls: BodyUrls, private val definitions: Map<String, LinkDefinition>) {
    private var heading: String? = null

    fun analyze(leaf: Leaf): LeafFindings {
        val text = leaf.text.text
        if (leaf.kind == LeafKind.Heading) {
            headingTextOf(text, leaf.from)?.let { heading = it }
        }
        val isHtml = leaf.kind == LeafKind.Html
        if ('<' !in text && "![" !in text) return NOTHING
        val scan = if (isHtml) {
            InlineScan(emptyList(), emptyList(), emptyList(), emptyList(), htmlTagsIn(text))
        } else {
            scanInlines(text, leaf.from, definitions)
        }
        val markup = LeafMarkup(text, scan)
        val marks = TreeMap<Int, Mark>()
        val found = collectImages(text, markup, marks)
        val wrappers = growMarks(text, markup.wrappers, marks)
        val whole = markup.elements.filter { it.open.name in HTML_CONTAINERS || it.open.name in HTML_HEADINGS }
            .map { SourceRange(it.start, it.end) }
        // HTML 块切开后两半各自补齐标签，链接不会断；markdown 里的强调和链接补不了，只能整段不切
        val atoms = mergeRanges(if (isHtml) whole else whole + wrappers)
        return LeafFindings(
            images = found.map { (at, image) -> PlacedImage(leaf.text.sourceOf(marks.floorKey(at) ?: at), image) },
            edits = LeafEditor(leaf, marks, hasLooseContainer = markup.hasLooseContainer).edits(),
            atoms = atoms.map { leaf.toSource(it) },
            elements = if (isHtml && found.isNotEmpty()) markup.elements.map { sourceElement(leaf, it) } else emptyList(),
            crossingTags = markup.tags.filter { it.name in HTML_CONTAINERS || it.name == "a" }
                .map { it.movedTo(leaf.text.sourceOf(it.start), leaf.text.sourceEndOf(it.end)) },
        )
    }

    private fun headingTextOf(text: String, from: Int): String? =
        inlinePlainText(text, from, definitions).trimEnd('#').trim().ifEmpty { null }

    private fun Leaf.toSource(range: SourceRange) = SourceRange(text.sourceOf(range.start), text.sourceEndOf(range.end))

    private fun sourceElement(leaf: Leaf, element: HtmlElement): SourceElement {
        val opening = leaf.text.text.substring(element.open.start, element.open.end)
        val range = leaf.toSource(SourceRange(element.start, element.end))
        return SourceElement(range.start, range.end, opening, element.open.name)
    }

    // MARK: 找图

    /** 把图和徽章的位置记进 [marks]，返回算数的图（位置 → 图） */
    private fun collectImages(text: String, markup: LeafMarkup, marks: TreeMap<Int, Mark>): List<Pair<Int, BodyImage>> {
        val found = ArrayList<Pair<Int, BodyImage>>()
        val links = Sweep(markup.links) { it.span.start until it.span.end }
        val headings = markup.elements.filter { it.open.name in HTML_HEADINGS }
        var nextHeading = 0
        var headingEnd = 0
        for (mention in markup.mentions) {
            while (nextHeading < headings.size && headings[nextHeading].start <= mention.start) {
                val element = headings[nextHeading++]
                // 写坏的层层嵌套只看最外层，免得同一段文字反复读
                if (element.start >= headingEnd) heading = textOf(text, element) ?: heading
                headingEnd = maxOf(headingEnd, element.end)
            }
            when (val address = addressOf(mention)) {
                ImageAddress.Badge -> marks[mention.start] = Mark(mention.end, isImage = false)
                ImageAddress.Unusable -> Unit
                is ImageAddress.Usable -> if (!mention.isIcon) {
                    marks[mention.start] = Mark(mention.end, isImage = true)
                    found += mention.start to BodyImage(
                        url = address.url,
                        darkUrl = mention.darkSource?.let(urls::image)?.let { (it as? ImageAddress.Usable)?.url },
                        caption = meaningfulAlt(altOf(mention), mention.sources) ?: heading,
                        link = links.around(mention.start, limit = 1).singleOrNull()?.let { urls.link(it.address) },
                    )
                }
            }
        }
        while (nextHeading < headings.size) {
            val element = headings[nextHeading++]
            if (element.start >= headingEnd) heading = textOf(text, element) ?: heading
            headingEnd = maxOf(headingEnd, element.end)
        }
        return found
    }

    private fun textOf(text: String, element: HtmlElement): String? =
        htmlPlainText(text.substring(element.open.end, element.close.start)).ifEmpty { null }

    /** 几个候选地址里有徽章就是徽章，否则取第一个能用的 */
    private fun addressOf(mention: Mention): ImageAddress {
        val candidates = mention.sources.map(urls::image)
        return candidates.find { it == ImageAddress.Badge }
            ?: candidates.find { it is ImageAddress.Usable }
            ?: ImageAddress.Unusable
    }

    private fun altOf(mention: Mention): String =
        if (mention.isMarkdown) inlinePlainText(mention.alt, 0, definitions) else collapseSpaces(mention.alt)

    private companion object {
        val NOTHING = LeafFindings(emptyList(), emptyList(), emptyList(), emptyList(), emptyList())
    }
}

/** 有意义的图注：空的、只是文件名或地址的不算 */
internal fun meaningfulAlt(alt: String, sources: List<String>): String? {
    val text = alt.trim()
    val files = sources.map { it.substringBefore('?').substringBefore('#').substringAfterLast('/').replace("%20", " ") }
    return when {
        text.isEmpty() || text in sources || text in files -> null
        text.startsWith("http://") || text.startsWith("https://") || hasImageExtension(text) -> null
        // 和文件名去掉扩展名一模一样的英文，多半是工具自动填的；中文文件名是人起的，留着
        text.all { it.code < 0x80 } && files.any { it.substringBeforeLast('.') == text } -> null
        // 往 GitHub 里粘贴截图时自动填的占位
        text.equals("image", ignoreCase = true) || text.equals("img", ignoreCase = true) -> null
        else -> text
    }
}

// MARK: 叶子里的写法

/** 一处图片写法；[sources] 按优先顺序列出候选地址 */
private class Mention(
    val start: Int,
    val end: Int,
    val sources: List<String>,
    val darkSource: String?,
    val alt: String,
    val isIcon: Boolean,
    val isMarkdown: Boolean,
)

/** 包在外面、内容去空后要一起去掉的写法：链接、强调 */
private class Wrapper(val span: InlineSpan, val address: String)

private class LeafMarkup(private val text: String, scan: InlineScan) {
    val tags: List<HtmlTag>
    val elements: List<HtmlElement>
    val links: List<Wrapper>
    val wrappers: List<Wrapper>
    val mentions: List<Mention>

    /** 有 HTML 表格、列表的标签在这个叶子里配不上对 */
    val hasLooseContainer: Boolean

    init {
        val allElements = pairElements(scan.tags)
        val code = mergeRanges(allElements.filter { it.open.name in HTML_CODE }.map { SourceRange(it.start, it.end) })
        // <pre>、<code> 里的一律当文字
        fun isInCode(start: Int) = code.containing(start) != null
        tags = scan.tags.filterNot { isInCode(it.start) }
        elements = allElements.filterNot { isInCode(it.start) }
        hasLooseContainer =
            tags.count { it.name in HTML_CONTAINERS } != 2 * elements.count { it.open.name in HTML_CONTAINERS }
        val anchors = elements.filter { it.open.name == "a" }.mapNotNull { element ->
            val href = element.open.attribute("href") ?: return@mapNotNull null
            Wrapper(InlineSpan(element.start, element.end, element.open.end, element.close.start), href)
        }
        links = (scan.links.map { Wrapper(it, it.destination) } + anchors).sortedBy { it.span.start }
        wrappers = links + scan.emphases.map { Wrapper(it, "") }
        mentions = (markdownMentions(scan.images.filterNot { isInCode(it.start) }) + htmlMentions())
            .sortedBy { it.start }
    }

    private fun markdownMentions(images: List<InlineSpan>): List<Mention> = images.map {
        val alt = text.substring(it.innerStart, it.innerEnd)
        Mention(it.start, it.end, listOf(it.destination), null, alt, isIcon = false, isMarkdown = true)
    }

    private fun htmlMentions(): List<Mention> {
        val pictures = elements.filter { it.open.name == "picture" }
        val pictureRanges = mergeRanges(pictures.map { SourceRange(it.start, it.end) })
        val alone = tags.filter { it.name == "img" && !it.isClosing && pictureRanges.containing(it.start) == null }
            .mapNotNull { mentionOf(it.start, it.end, it, emptyList()) }
        return alone + pictureRanges.mapNotNull { range ->
            val inside = tags.between(range.start, range.end).filterNot { it.isClosing }
            val image = inside.find { it.name == "img" } ?: return@mapNotNull null
            mentionOf(range.start, range.end, image, inside.filter { it.name == "source" })
        }
    }

    private fun mentionOf(start: Int, end: Int, image: HtmlTag, themed: List<HtmlTag>): Mention? {
        fun sourceFor(theme: String) = themed.find { isForTheme(it, theme) }?.attribute("srcset")?.let(::firstOfSrcset)
        val plain = image.attribute("src")?.takeIf { it.isNotBlank() } ?: image.attribute("srcset")?.let(::firstOfSrcset)
        val sources = listOfNotNull(sourceFor("light"), plain)
        if (sources.isEmpty()) return null
        return Mention(
            start, end, sources, sourceFor("dark"), image.attribute("alt").orEmpty(), isIcon(image), isMarkdown = false,
        )
    }

    /** media="(prefers-color-scheme: dark)" */
    private fun isForTheme(source: HtmlTag, theme: String): Boolean {
        val media = source.attribute("media")?.lowercase() ?: return false
        return media.substringAfter("prefers-color-scheme", "").trimStart(' ', ':').startsWith(theme)
    }

    /** "a.png 1x, b.png 2x" 取第一个地址 */
    private fun firstOfSrcset(srcset: String): String? =
        srcset.trim().takeWhile { !it.isWhitespace() }.trimEnd(',').ifEmpty { null }

    private fun isIcon(image: HtmlTag): Boolean {
        val style = image.attribute("style").orEmpty().split(';').associate { rule ->
            rule.substringBefore(':').trim().lowercase() to rule.substringAfter(':', "")
        }
        return listOf("width", "height").any { side ->
            listOfNotNull(image.attribute(side), style[side]).mapNotNull(::pixelsOf).any { it < MIN_IMAGE_SIZE }
        }
    }

    /** "40"、"40px"；百分比之类说不准实际大小，不算写明 */
    private fun pixelsOf(size: String): Double? = size.trim().lowercase().removeSuffix("px").trim().toDoubleOrNull()

    private fun List<HtmlTag>.between(start: Int, end: Int): List<HtmlTag> {
        val from = binarySearch { it.start.compareTo(start) }.let { if (it < 0) -it - 1 else it }
        return subList(from, size).asSequence().takeWhile { it.start < end }.toList()
    }
}

// MARK: 取走

/** 要取走的一段；[isImage] 为假是徽章：只有整行都空了才取走 */
internal class Mark(val end: Int, val isImage: Boolean)

/**
 * 链接、强调里只有图时，外壳跟着图一起取走（[![图](a)](b)、**![图](a)**）。
 * 由内到外一层层看；返回取不走的外壳（里面还有文字）。
 */
private fun growMarks(text: String, wrappers: List<Wrapper>, marks: TreeMap<Int, Mark>): List<SourceRange> {
    val kept = ArrayList<SourceRange>()
    for (wrapper in wrappers.sortedBy { it.span.end - it.span.start }) {
        val span = wrapper.span
        val inside = kindsIfBlank(text, span.innerStart, span.innerEnd, marks)
        if (inside == null || inside.size != 1) {
            kept += SourceRange(span.start, span.end)
            continue
        }
        marks.subMap(span.start, span.end).clear()
        marks[span.start] = Mark(span.end, isImage = inside.single())
    }
    return kept
}

/** 除了 [marks] 就只有空白（含 &nbsp; 和 <br>）时，返回里面有哪几种；还有别的东西返回 null */
private fun kindsIfBlank(text: String, from: Int, to: Int, marks: TreeMap<Int, Mark>): Set<Boolean>? {
    val kinds = HashSet<Boolean>()
    var i = from
    while (i < to) {
        val mark = marks[i]
        if (mark != null) kinds += mark.isImage
        i = mark?.end ?: blankEnd(text, i) ?: return null
    }
    return kinds.takeIf { i <= to }
}

private fun blankEnd(text: String, at: Int): Int? = when {
    text[at].isWhitespace() -> at + 1
    text.startsWith("&nbsp;", at) -> at + "&nbsp;".length
    text[at] == '<' -> readHtmlTag(text, at)?.takeIf { it.name == "br" }?.end
    else -> null
}

/** 把要取走的段变成对原文的改动，按行处理：取空了的行整行删，免得多出空行把段落或列表拆开 */
private class LeafEditor(
    private val leaf: Leaf,
    private val marks: TreeMap<Int, Mark>,
    /** 里面有和别的块配对的 </table> 之类：不能整块去掉 */
    private val hasLooseContainer: Boolean,
) {
    private val text = leaf.text

    fun edits(): List<Edit> {
        if (isOnlyMarks()) return listOf(Edit(text.views.first().line.start, text.views.last().line.next, ""))
        val edits = ArrayList<Edit>()
        var isEmptied = marks.isNotEmpty()
        val canStartBlock = leaf.kind == LeafKind.Paragraph || leaf.underline != null
        var line = if (leaf.from < text.text.length) text.lineOf(leaf.from) else text.lineCount
        var lastKept = -1
        while (line < text.lineCount) {
            val last = lastGluedLine(line)
            val start = maxOf(text.lineStart(line), leaf.from)
            val inside = marks.subMap(start, true, text.lineEnd(last), false)
            val isBlank = inside.isNotEmpty() && kindsIfBlank(text.text, start, text.lineEnd(last), marks) != null
            if (isBlank) {
                edits += emptiedLines(line, last, inside.values)
            } else {
                val removals = inside.entries.mapNotNull { removal(it.key, it.value) }
                edits += if (canStartBlock) escapeLineStart(start, removals, isEmptied && edits.isNotEmpty()) else removals
                isEmptied = false
                lastKept = last
            }
            line = last + 1
        }
        if (isEmptied) leaf.underline?.let { edits += Edit(it.start, it.next, "") }
        return if (canStartBlock && lastKept in 0 until text.lineCount - 1) dropDanglingBreak(edits, lastKept) else edits
    }

    /** 段落末尾几行都拿走了，剩下的最后一行若以换行反斜杠结尾，去掉它 */
    private fun dropDanglingBreak(edits: List<Edit>, line: Int): List<Edit> {
        val lineText = text.text.substring(text.lineStart(line), text.lineEnd(line))
        val end = endBeforeBreak(lineText)
        if (end == lineText.length) return edits
        val at = text.sourceOf(text.lineStart(line) + end)
        return (edits + Edit(at, at + 1, "")).sortedBy { it.start }
    }

    /** 行首的图拿走后（或前面几行都拿走后），剩下的开头碰巧像列表、标题的加转义 */
    private fun escapeLineStart(start: Int, removals: List<Edit>, isNowFirst: Boolean): List<Edit> {
        var from = text.sourceOf(start)
        val leading = removals.takeWhile { removal -> (removal.start == from).also { if (it) from = removal.end } }
        if (leading.isEmpty() && !isNowFirst) return removals
        val rest = text.text.substring(start + from - text.sourceOf(start))
        val at = blockMarkerAt(rest) ?: return removals
        val rests = removals.drop(leading.size)
        // 反斜杠插在开头时并进前一处改动：同一位置只留一处改动
        return if (at == 0 && leading.isNotEmpty()) {
            leading.dropLast(1) + leading.last().let { Edit(it.start, it.end, "\\") } + rests
        } else {
            leading + Edit(from + at, from + at, "\\") + rests
        }
    }

    /** 整块除了图和徽章只剩空壳标签（<p align="center">…</p>）：整块去掉，不留看不见的空段 */
    private fun isOnlyMarks(): Boolean {
        val canGo = leaf.kind == LeafKind.Html || leaf.kind == LeafKind.Paragraph
        if (!canGo || hasLooseContainer || marks.isEmpty() || leaf.from > 0 || text.views.first().hasListMarker) return false
        val rest = StringBuilder()
        var i = 0
        for ((start, mark) in marks) {
            rest.append(text.text, i, start)
            i = mark.end
        }
        return isEmptyMarkup(rest.append(text.text, i, text.text.length).toString())
    }

    /** 取走的段可能跨行（<img 换行写属性）：跨到的几行当一组 */
    private fun lastGluedLine(first: Int): Int {
        var line = first
        while (line + 1 < text.lineCount) {
            val mark = marks.floorEntry(text.lineEnd(line)) ?: break
            if (mark.value.end <= text.lineEnd(line)) break
            line = text.lineOf(mark.value.end - 1)
        }
        return line
    }

    private fun emptiedLines(first: Int, last: Int, inside: Collection<Mark>): List<Edit> {
        val hasImage = inside.any { it.isImage }
        val isListItem = text.views[first].hasListMarker
        return when {
            leaf.kind == LeafKind.TableCell || isListItem && !hasImage ->
                marks.subMap(text.lineStart(first), true, text.lineEnd(last), false).entries.mapNotNull { removal(it.key, it.value) }
            isListItem -> listOf(Edit(text.sourceOf(text.lineStart(first)), text.views[last].line.end, PLACEHOLDER))
            else -> listOf(Edit(text.views[first].line.start, text.views[last].line.next, ""))
        }
    }

    /** 行里还有别的文字：只取走图，顺带收掉多出来的空格（行尾留两个空格会变成换行） */
    private fun removal(at: Int, mark: Mark): Edit? {
        if (!mark.isImage) return null
        val content = text.text
        var start = at
        var end = mark.end
        if (at == 0 || content[at - 1] in " \n[") {
            while (end < content.length && content[end] == ' ') end++
        }
        if (leaf.kind != LeafKind.TableCell && (end == content.length || content[end] == '\n')) {
            while (start > 0 && content[start - 1] == ' ') start--
        }
        return Edit(text.sourceOf(start), text.sourceEndOf(end), "")
    }
}

// MARK: 区间

/** 合并重叠的区间，按位置排好 */
internal fun mergeRanges(ranges: List<SourceRange>): List<SourceRange> {
    val merged = ArrayList<SourceRange>()
    for (range in ranges.sortedBy { it.start }) {
        val last = merged.lastOrNull()
        if (last != null && range.start < last.end) {
            merged[merged.lastIndex] = SourceRange(last.start, maxOf(last.end, range.end))
        } else {
            merged += range
        }
    }
    return merged
}

/** 包含 [pos] 的那一段；要求已经过 [mergeRanges] */
internal fun List<SourceRange>.containing(pos: Int): SourceRange? {
    val index = binarySearch { it.start.compareTo(pos) }.let { if (it < 0) -it - 2 else it }
    return getOrNull(index)?.takeIf { pos < it.end }
}

/** 位置只往前走时，查「包着这里的有哪些」：一遍扫完，不必每次从头找。[sorted] 按开始位置排好 */
internal class Sweep<T>(private val sorted: List<T>, private val rangeOf: (T) -> IntRange) {
    private val open = ArrayList<T>()
    private var next = 0

    /** 由外到内，至多取最里面的 [limit] 层 */
    fun around(pos: Int, limit: Int): List<T> {
        while (next < sorted.size && rangeOf(sorted[next]).first <= pos) open += sorted[next++]
        while (open.isNotEmpty() && rangeOf(open.last()).last < pos) open.removeAt(open.lastIndex)
        return open.takeLast(limit)
    }
}
