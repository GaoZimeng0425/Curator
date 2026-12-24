package dev.curator.reader.ui.detail

// 正文的块结构：哪几行是代码、标题、列表、引用、表格、HTML 块、段落。
// org.commonmark 只在运行时类路径上（compose-richtext 没把它作为接口依赖传出来），编译期用不到；
// 渲染端的语法树又不带原文位置，切不了原文。所以这里按 CommonMark 规则自己扫行，只取切图需要的那部分。

internal enum class BlockKind { Paragraph, Heading, Html, Code, Rule, Quote, ItemList, Table, Definitions }

internal enum class LeafKind { Paragraph, Heading, Html, TableCell }

/** 装着行内内容的最小单位：一个段落、标题、HTML 块或表格单元格 */
internal class Leaf(
    val kind: LeafKind,
    val text: LeafText,
    /** 从这里开始才是内容（段落开头的链接定义已经读走） */
    val from: Int = 0,
    /** 下划线式标题的那条线：标题去空时一起删 */
    val underline: SourceLine? = null,
)

/** 最外层的一块；[start, end) 是原文位置，不含最后的换行 */
internal class Block(
    val kind: BlockKind,
    val start: Int,
    val end: Int,
    val leaves: List<Leaf>,
    val lineCount: Int,
)

/** 链接定义 [label]: 地址；[source] 是可以原样搬到别处的写法 */
internal class LinkDefinition(val destination: String, val source: String)

internal class BlockTree(val blocks: List<Block>, val definitions: Map<String, LinkDefinition>)

internal fun parseBlocks(markdown: String): BlockTree = BlockParser(markdown).parse()

/**
 * 段落里的一截挪到行首后，会不会被当成列表、标题、引用之类（「图 - 说明」去掉图就剩「- 说明」）。
 * 会的话返回该在哪里插反斜杠，不会返回 null。
 */
internal fun blockMarkerAt(text: String): Int? {
    val kind = parseBlocks(text.substringBefore('\n')).blocks.firstOrNull()?.kind
    if (kind == null || kind == BlockKind.Paragraph || kind == BlockKind.Html) return null
    val start = text.indexOfFirst { !it.isWhitespace() }
    return start + text.substring(start).indexOfFirst { !it.isAsciiDigit() }
}

/** 行尾的反斜杠表示换行；后面没有下一行了它就会照字面显示。返回去掉它之后的结尾 */
internal fun endBeforeBreak(text: String): Int {
    val slashes = text.length - text.trimEnd('\\').length
    return if (slashes % 2 == 1) text.length - 1 else text.length
}

/** 引用、列表最多往里拆这么多层：正常的不过三五层，封顶是防一行几万个 > 把栈撑爆 */
private const val MAX_DEPTH = 24

private class BlockParser(private val src: String) {
    private val definitions = LinkedHashMap<String, LinkDefinition>()

    fun parse(): BlockTree {
        val blocks = scan(sourceLines().map { LineView(src, it, it.start, 0, 0, false) }, depth = 0)
        return BlockTree(blocks, definitions)
    }

    private fun sourceLines(): List<SourceLine> {
        val lines = ArrayList<SourceLine>()
        var start = 0
        while (start < src.length) {
            var end = start
            while (end < src.length && src[end] != '\n' && src[end] != '\r') end++
            val isCrLf = end + 1 < src.length && src[end] == '\r' && src[end + 1] == '\n'
            val next = minOf(src.length, end + if (isCrLf) 2 else 1)
            lines += SourceLine(start, end, next)
            start = next
        }
        return lines
    }

    private fun scan(views: List<LineView>, depth: Int): List<Block> {
        val blocks = ArrayList<Block>()
        var i = 0
        while (i < views.size) {
            if (views[i].isBlank) {
                i++
                continue
            }
            val block = blockAt(views, i, depth)
            blocks += block
            i += block.lineCount
        }
        return blocks
    }

    private fun blockAt(views: List<LineView>, i: Int, depth: Int): Block {
        val view = views[i]
        val fence = fenceOf(view)
        val html = htmlRuleOf(view)
        return when {
            view.indent >= 4 -> indentedCode(views, i)
            fence != null -> fencedCode(views, i, fence)
            atxLevelOf(view) > 0 -> atxHeading(views, i)
            isRule(view) -> block(BlockKind.Rule, views, i, i + 1)
            view.first == '>' && depth < MAX_DEPTH -> quote(views, i, depth)
            depth < MAX_DEPTH && listMarkerOf(view) != null -> itemList(views, i, depth)
            html != null -> htmlBlock(views, i, html)
            else -> table(views, i) ?: paragraph(views, i)
        }
    }

    private fun block(kind: BlockKind, views: List<LineView>, from: Int, to: Int, leaves: List<Leaf> = emptyList()) =
        Block(kind, views[from].line.start, views[to - 1].line.end, leaves, to - from)

    // MARK: 代码

    private class Fence(val char: Char, val length: Int)

    private fun fenceOf(view: LineView): Fence? {
        if (view.indent > 3 || view.isBlank || (view.first != '`' && view.first != '~')) return null
        val length = runLength(view.textStart, view.line.end)
        if (length < 3) return null
        // 反引号围栏的说明文字里不能再有反引号，否则是行内代码
        if (view.first == '`' && src.indexOf('`', view.textStart + length).let { it >= 0 && it < view.line.end }) return null
        return Fence(view.first, length)
    }

    private fun closesFence(view: LineView, fence: Fence): Boolean {
        if (view.indent > 3 || view.isBlank || view.first != fence.char) return false
        val length = runLength(view.textStart, view.line.end)
        return length >= fence.length && isBlankBetween(view.textStart + length, view.line.end)
    }

    private fun fencedCode(views: List<LineView>, i: Int, fence: Fence): Block {
        var j = i + 1
        while (j < views.size && !closesFence(views[j], fence)) j++
        return block(BlockKind.Code, views, i, minOf(j + 1, views.size))
    }

    private fun indentedCode(views: List<LineView>, i: Int): Block {
        var end = i + 1
        var j = i + 1
        while (j < views.size && (views[j].isBlank || views[j].indent >= 4)) {
            if (!views[j].isBlank) end = j + 1
            j++
        }
        return block(BlockKind.Code, views, i, end)
    }

    // MARK: 标题与分隔线

    private fun atxLevelOf(view: LineView): Int {
        if (view.indent > 3 || view.isBlank || view.first != '#') return 0
        val length = runLength(view.textStart, view.line.end)
        val after = view.textStart + length
        return if (length <= 6 && (after == view.line.end || src[after] == ' ' || src[after] == '\t')) length else 0
    }

    private fun atxHeading(views: List<LineView>, i: Int): Block {
        val content = views[i].afterMarker(atxLevelOf(views[i]))
        return block(BlockKind.Heading, views, i, i + 1, listOf(Leaf(LeafKind.Heading, LeafText.of(src, listOf(content)))))
    }

    private fun isSetextUnderline(view: LineView): Boolean {
        if (view.indent > 3 || view.isBlank || (view.first != '=' && view.first != '-')) return false
        return isBlankBetween(view.textStart + runLength(view.textStart, view.line.end), view.line.end)
    }

    private fun isRule(view: LineView): Boolean {
        if (view.indent > 3 || view.isBlank || view.first !in "-*_") return false
        var count = 0
        for (p in view.textStart until view.line.end) {
            if (src[p] == view.first) count++ else if (src[p] != ' ' && src[p] != '\t') return false
        }
        return count >= 3
    }

    // MARK: 引用

    private fun quote(views: List<LineView>, i: Int, depth: Int): Block {
        val inner = ArrayList<LineView>()
        val state = LazyState()
        var j = i
        while (j < views.size && !views[j].isBlank) {
            val view = views[j]
            val isMarked = view.indent <= 3 && view.first == '>'
            if (!isMarked && !(state.isParagraphOpen && !interruptsParagraph(view))) break
            val content = if (isMarked) view.afterMarker(1).dropColumns(1) else view
            inner += content
            state.add(content)
            j++
        }
        return block(BlockKind.Quote, views, i, j, scan(inner, depth + 1).flatMap { it.leaves })
    }

    // MARK: 列表

    /** [type] 相同才是同一个列表（- 和 * 不同，1. 和 1) 不同）；[offset] 是内容开始的列 */
    private class ListMarker(val type: Char, val offset: Int, val canInterrupt: Boolean, val content: LineView)

    private fun listMarkerOf(view: LineView): ListMarker? {
        if (view.indent > 3 || view.isBlank) return null
        val end = view.line.end
        var p = view.textStart
        while (p < end && src[p].isAsciiDigit() && p - view.textStart < 9) p++
        val digits = p - view.textStart
        if (p >= end || src[p] !in (if (digits == 0) "-+*" else ".)")) return null
        if (p + 1 < end && src[p + 1] != ' ' && src[p + 1] != '\t') return null
        val width = digits + 1
        val rest = view.afterMarker(width, isListMarker = true)
        val gap = if (rest.isBlank || rest.indent > 4) 1 else rest.indent
        val startsAtOne = digits == 0 || src.substring(view.textStart, p).toInt() == 1
        return ListMarker(src[p], view.indent + width + gap, !rest.isBlank && startsAtOne, rest.dropColumns(gap))
    }

    private fun itemList(views: List<LineView>, i: Int, depth: Int): Block {
        val leaves = ArrayList<Leaf>()
        var marker = checkNotNull(listMarkerOf(views[i]))
        var item = arrayListOf(marker.content)
        val state = LazyState().apply { add(marker.content) }
        var end = i + 1
        var j = i + 1
        while (j < views.size) {
            val view = views[j++]
            if (view.isBlank) {
                // 空的列表项后面再空一行就结束了，之后缩进的内容不归它
                if (item.size == 1 && item[0].isBlank) marker = ListMarker(marker.type, Int.MAX_VALUE, false, marker.content)
                item += view
                state.add(view)
                continue
            }
            val afterBlank = views[j - 2].isBlank
            val next = if (view.indent >= marker.offset || isRule(view)) null else listMarkerOf(view)
            when {
                view.indent >= marker.offset -> item += view.dropColumns(marker.offset)
                next != null && next.type == marker.type -> {
                    leaves += scan(item, depth + 1).flatMap { it.leaves }
                    marker = next
                    item = arrayListOf(next.content)
                    state.reset()
                }
                !afterBlank && state.isParagraphOpen && !interruptsParagraph(view) -> item += view
                else -> break
            }
            state.add(item.last())
            end = j
        }
        leaves += scan(item, depth + 1).flatMap { it.leaves }
        return block(BlockKind.ItemList, views, i, end, leaves)
    }

    /**
     * 容器里最后一行是不是还开着的段落：是的话，下一行没写 > 或没缩进也仍归它（CommonMark 的 lazy continuation）。
     */
    private inner class LazyState {
        var isParagraphOpen = false
            private set
        private var fence: Fence? = null
        private var isInHtml = false

        fun reset() {
            isParagraphOpen = false
            fence = null
            isInHtml = false
        }

        fun add(content: LineView) {
            val openFence = fence
            val view = innermost(content, stopAtLists = openFence != null)
            val newFence = fenceOf(view)
            when {
                openFence != null -> if (closesFence(view, openFence)) fence = null
                view.isBlank -> {
                    isParagraphOpen = false
                    isInHtml = false
                }
                view.indent >= 4 && !isParagraphOpen -> Unit
                newFence != null -> {
                    fence = newFence
                    isParagraphOpen = false
                }
                atxLevelOf(view) > 0 || isRule(view) -> isParagraphOpen = false
                htmlRuleOf(view)?.let { it.canInterrupt || !isParagraphOpen } == true -> {
                    isInHtml = true
                    isParagraphOpen = false
                }
                else -> isParagraphOpen = !isInHtml
            }
        }

        private fun innermost(content: LineView, stopAtLists: Boolean): LineView {
            var view = content
            repeat(MAX_DEPTH) {
                val marker = if (stopAtLists || isRule(view)) null else listMarkerOf(view)
                view = when {
                    !view.isBlank && view.indent <= 3 && view.first == '>' -> view.afterMarker(1).dropColumns(1)
                    marker != null -> marker.content
                    else -> return view
                }
            }
            return view
        }
    }

    // MARK: HTML 块

    /** [closers] 为空表示到空行为止，否则到出现其中任何一个的那行为止 */
    private class HtmlRule(val closers: List<String>, val canInterrupt: Boolean)

    private fun htmlRuleOf(view: LineView): HtmlRule? {
        if (view.indent > 3 || view.isBlank || view.first != '<') return null
        val at = view.textStart
        val end = view.line.end
        return when {
            src.startsWith("<!--", at) -> HtmlRule(listOf("-->"), true)
            src.startsWith("<?", at) -> HtmlRule(listOf("?>"), true)
            src.startsWith("<![CDATA[", at) -> HtmlRule(listOf("]]>"), true)
            src.startsWith("<!", at) && at + 2 < end && src[at + 2].isAsciiLetter() -> HtmlRule(listOf(">"), true)
            else -> htmlTagRuleOf(at, end)
        }
    }

    private fun htmlTagRuleOf(at: Int, end: Int): HtmlRule? {
        val nameStart = if (at + 1 < end && src[at + 1] == '/') at + 2 else at + 1
        var p = nameStart
        while (p < end && (src[p].isAsciiLetter() || src[p].isAsciiDigit())) p++
        val name = src.substring(nameStart, p).lowercase()
        val isNameEnded = p == end || src[p] in " \t>" || src.startsWith("/>", p)
        if (isNameEnded && nameStart == at + 1 && name in RAW_TEXT_TAGS) return HtmlRule(RAW_TEXT_CLOSERS, true)
        if (isNameEnded && name in HTML_BLOCK_TAGS) return HtmlRule(emptyList(), true)
        // 其余标签要整个写在一行、后面没有别的东西才算 HTML 块，而且不能打断段落
        val tag = readHtmlTag(src, at, end) ?: return null
        return if (tag.name !in RAW_TEXT_TAGS && isBlankBetween(tag.end, end)) HtmlRule(emptyList(), false) else null
    }

    private fun htmlBlock(views: List<LineView>, i: Int, rule: HtmlRule): Block {
        var j = i
        if (rule.closers.isEmpty()) {
            while (j < views.size && !views[j].isBlank) j++
        } else {
            while (j < views.size && !containsAny(views[j], rule.closers)) j++
            j = minOf(j + 1, views.size)
        }
        val leaf = Leaf(LeafKind.Html, LeafText.of(src, views.subList(i, j)))
        return block(BlockKind.Html, views, i, j, listOf(leaf))
    }

    private fun containsAny(view: LineView, closers: List<String>): Boolean {
        val text = src.substring(view.textStart, view.line.end)
        return closers.any { text.contains(it, ignoreCase = true) }
    }

    // MARK: 表格

    /** 认法跟着渲染端（commonmark-java 的表格扩展）：表头必须是第一行，之后每行都要有竖线 */
    private fun table(views: List<LineView>, i: Int): Block? {
        if (i + 1 >= views.size || !hasPipe(views[i]) || !isDelimiterRow(views[i + 1])) return null
        val header = cellsOf(views[i])
        if (cellsOf(views[i + 1]).size < header.size) return null
        val leaves = ArrayList(header)
        var j = i + 2
        while (j < views.size && !views[j].isBlank && hasPipe(views[j]) && !interruptsParagraph(views[j])) {
            leaves += cellsOf(views[j])
            j++
        }
        return block(BlockKind.Table, views, i, j, leaves)
    }

    private fun hasPipe(view: LineView): Boolean {
        for (p in view.textStart until view.line.end) if (src[p] == '|') return true
        return false
    }

    private fun isDelimiterRow(view: LineView): Boolean {
        if (view.isBlank || view.indent > 3 || !hasPipe(view)) return false
        for (p in view.textStart until view.line.end) if (src[p] !in "|:- \t") return false
        return cellsOf(view).all { cell ->
            val dashes = cell.text.text.trim().removePrefix(":").removeSuffix(":")
            dashes.isNotEmpty() && dashes.all { it == '-' }
        }
    }

    private fun cellsOf(view: LineView): List<Leaf> {
        val cells = ArrayList<Leaf>()
        var start = view.textStart + if (view.first == '|') 1 else 0
        var p = start
        while (p < view.line.end) {
            if (src[p] == '\\') {
                p += 2
                continue
            }
            if (src[p] == '|') {
                cells += Leaf(LeafKind.TableCell, LeafText.ofCell(src, view, start, p))
                start = p + 1
            }
            p++
        }
        if (!isBlankBetween(start, view.line.end)) {
            cells += Leaf(LeafKind.TableCell, LeafText.ofCell(src, view, start, view.line.end))
        }
        return cells
    }

    // MARK: 段落

    private fun interruptsParagraph(view: LineView): Boolean = view.indent <= 3 && !view.isBlank && (
        view.first == '>' || atxLevelOf(view) > 0 || fenceOf(view) != null || isRule(view) ||
            listMarkerOf(view)?.canInterrupt == true || htmlRuleOf(view)?.canInterrupt == true
        )

    private fun paragraph(views: List<LineView>, i: Int): Block {
        var j = i + 1
        while (j < views.size && !views[j].isBlank && !isSetextUnderline(views[j]) && !interruptsParagraph(views[j])) j++
        val text = LeafText.of(src, views.subList(i, j))
        val from = readDefinitions(text.text)
        val isAllDefinitions = isBlankText(text.text, from)
        if (!isAllDefinitions && j < views.size && isSetextUnderline(views[j])) {
            val leaf = Leaf(LeafKind.Heading, text, from, underline = views[j].line)
            return block(BlockKind.Heading, views, i, j + 1, listOf(leaf))
        }
        if (isAllDefinitions) return block(BlockKind.Definitions, views, i, j)
        return block(BlockKind.Paragraph, views, i, j, listOf(Leaf(LeafKind.Paragraph, text, from)))
    }

    /** 读走段落开头的链接定义，返回剩下内容的位置；同名的以先出现的为准 */
    private fun readDefinitions(text: String): Int {
        var from = 0
        while (from < text.length) {
            val found = readLinkDefinition(text, from) ?: break
            definitions.putIfAbsent(
                normalizeLabel(found.label),
                LinkDefinition(found.destination, text.substring(from, found.end).trim()),
            )
            from = minOf(found.end + 1, text.length)
        }
        return from
    }

    // MARK: 小工具

    private fun runLength(from: Int, limit: Int): Int {
        var p = from
        while (p < limit && src[p] == src[from]) p++
        return p - from
    }

    private fun isBlankBetween(from: Int, to: Int): Boolean {
        for (p in from until to) if (src[p] != ' ' && src[p] != '\t') return false
        return true
    }

    private fun isBlankText(text: String, from: Int): Boolean {
        for (p in from until text.length) if (!text[p].isWhitespace()) return false
        return true
    }
}

private val RAW_TEXT_TAGS = setOf("pre", "script", "style", "textarea")

private val RAW_TEXT_CLOSERS = RAW_TEXT_TAGS.map { "</$it>" }

/** CommonMark 规定单凭标签名就能开 HTML 块的那些标签 */
internal val HTML_BLOCK_TAGS = setOf(
    "address", "article", "aside", "base", "basefont", "blockquote", "body", "caption", "center", "col", "colgroup",
    "dd", "details", "dialog", "dir", "div", "dl", "dt", "fieldset", "figcaption", "figure", "footer", "form", "frame",
    "frameset", "h1", "h2", "h3", "h4", "h5", "h6", "head", "header", "hr", "html", "iframe", "legend", "li", "link",
    "main", "menu", "menuitem", "nav", "noframes", "ol", "optgroup", "option", "p", "param", "section", "source",
    "summary", "table", "tbody", "td", "tfoot", "th", "thead", "title", "tr", "track", "ul",
)
