package dev.curator.reader.ui.detail

// 详情正文切图：把 markdown 变成「文字段和图片按顺序排好的列表」。
// 文字段照旧交给 markdown 渲染，图由界面自己画（图条、大图）。纯解析，不碰界面。
//
// 分工：BodyBlocks 看出块结构 → BodyInlines / BodyHtml 找出行内写法和标签 → BodyLeaves 决定哪些算图、
// 拿走后原文怎么改 → 这里按顺序拼成段落列表。地址补全和徽章判断在 BodyUrls。

/** 正文里的一张图。地址都已补全，可以直接拿去加载 */
data class BodyImage(
    val url: String,
    /** 深色主题用的地址：只有 <picture> 给了 prefers-color-scheme: dark 才有 */
    val darkUrl: String? = null,
    /** 图注：有意义的 alt，没有就用上方最近的标题 */
    val caption: String? = null,
    /** 点出去的链接 */
    val link: String? = null,
)

sealed interface BodySegment {
    /** 一段 markdown，可以单独渲染（用到的引用式链接定义已经带上） */
    data class Text(val markdown: String) : BodySegment

    /** 一张图；[index] 是它在 [BodyContent.images] 里的下标 */
    data class Image(val index: Int) : BodySegment
}

data class BodyContent(
    val segments: List<BodySegment>,
    /** 整条正文的图，按首次出现的顺序；同一地址只有一张，图注和链接以首次出现的为准 */
    val images: List<BodyImage>,
)

/**
 * 切开正文。[itemUrl] 是条目链接，用来补全相对地址；没有它相对地址就不算图。
 *
 * - 没有图时返回一段与原文相同的文字。
 * - 段落中间的图就地切开；列表、引用、表格、标题里的图排在那一整块后面，块里只少了图。
 * - 徽章、图标、.svg、补不全的地址不算图，原文留在文字里；只剩徽章的行整行去掉。
 */
fun parseBody(markdown: String, itemUrl: String?): BodyContent = BodyAssembler(markdown, itemUrl).assemble()

/** 切开 HTML 块时最多补这么多层标签：正常的不过几层，封顶是防写坏的正文把每一段都撑大 */
private const val MAX_REOPENED = 16

private val BLANKS = charArrayOf(' ', '\t', '\r', '\n')

private class BodyAssembler(private val src: String, itemUrl: String?) {
    private val tree = parseBlocks(src)
    private val urls = BodyUrls(itemUrl)

    private val segments = ArrayList<BodySegment>()
    private val images = ArrayList<BodyImage>()
    private val indexByUrl = HashMap<String, Int>()

    /** 跨块的 <a>，按开始位置查 */
    private var anchorAcross = emptyMap<Int, CrossingElement>()
    private var anchorRanges = emptyList<SourceRange>()

    /** 还没成段的文字 */
    private val pending = StringBuilder()

    fun assemble(): BodyContent {
        val analyzer = LeafAnalyzer(urls, tree.definitions)
        val findings = tree.blocks.map { block -> block.leaves.map(analyzer::analyze) }
        if (findings.all { leaves -> leaves.all { it.images.isEmpty() && it.edits.isEmpty() } }) {
            return BodyContent(listOf(BodySegment.Text(src)), emptyList())
        }
        val crossing = elementsAcrossBlocks(findings)
        val containers = mergeRanges(crossing.filter { it.element.open.name in HTML_CONTAINERS }.map { it.blocks })
        val anchors = crossing.filter { it.element.open.name == "a" }
        anchorAcross = anchors.associateBy { it.element.start }
        anchorRanges = mergeRanges(anchors.map { SourceRange(it.element.start, it.element.end) })
        val held = ArrayList<PlacedImage>()
        var cursor = 0
        tree.blocks.forEachIndexed { index, block ->
            pending.append(src, cursor, block.start)
            cursor = block.end
            val leaves = findings[index]
            val container = containers.containing(block.start)
            if (container == null && canSplit(block)) {
                appendSplit(block, leaves.single())
                return@forEachIndexed
            }
            pending.append(edited(block.start, block.end, leaves.flatMap { it.edits }))
            leaves.forEach { held += it.images }
            if (container == null || container.end <= block.end) {
                held.forEach(::appendImage)
                held.clear()
            }
        }
        pending.append(src, cursor, src.length)
        flushText()
        return BodyContent(segments, images)
    }

    private fun canSplit(block: Block) = block.kind == BlockKind.Paragraph || block.kind == BlockKind.Html

    /** 开始和结束标签落在不同的块里；[blocks] 是从头一块开头到末一块结尾 */
    private class CrossingElement(val element: HtmlElement, val blocks: SourceRange)

    /**
     * HTML 里写了空行就会被拆成好几块。表格、列表从开始标签到结束标签仍当一整块，图排在它后面；
     * <a> 只用来给里面的图补链接。
     */
    private fun elementsAcrossBlocks(findings: List<List<LeafFindings>>): List<CrossingElement> {
        val starts = tree.blocks.map { it.start }
        fun blockAt(pos: Int) = starts.binarySearch(pos).let { if (it < 0) -it - 2 else it }
        val tags = tree.blocks.indices.filter { canSplit(tree.blocks[it]) }.flatMap { findings[it].single().crossingTags }
        return pairElements(tags).mapNotNull { element ->
            val first = blockAt(element.start)
            val last = blockAt(element.close.start)
            if (first == last) return@mapNotNull null
            CrossingElement(element, SourceRange(tree.blocks[first].start, tree.blocks[last].end))
        }
    }

    // MARK: 切开一块

    private fun appendSplit(block: Block, found: LeafFindings) {
        if (found.images.isEmpty() && found.edits.isEmpty()) {
            pending.append(src, block.start, block.end)
            return
        }
        val elements = Sweep(found.elements) { it.start + 1 until it.end }
        var from = block.start
        var reopened = ""
        found.images.forEachIndexed { index, placed ->
            val cut = maxOf(from, cutFor(placed.at, found))
            val open = elements.around(cut, MAX_REOPENED)
            val closing = open.asReversed().joinToString("") { "</${it.name}>" }
            appendPiece(block, edited(from, cut, found.edits), reopened, closing, isFirst = index == 0, isLast = false)
            appendImage(placed)
            from = cut
            reopened = open.joinToString("") { it.opening }
        }
        val rest = edited(from, block.end, found.edits)
        appendPiece(block, rest, reopened, "", isFirst = found.images.isEmpty(), isLast = true)
    }

    /** 图在不能切开的一段里（强调、带文字的链接）就切在那段后面 */
    private fun cutFor(at: Int, found: LeafFindings): Int {
        found.atoms.containing(at)?.let { return it.end }
        val index = found.edits.binarySearch { it.start.compareTo(at) }.let { if (it < 0) -it - 2 else it }
        return found.edits.getOrNull(index)?.takeIf { at < it.end }?.start ?: at
    }

    private fun appendPiece(
        block: Block, text: String, reopened: String, closing: String, isFirst: Boolean, isLast: Boolean,
    ) {
        if (isEmptyMarkup(text)) return
        val body = if (isFirst) text.trimEnd() else text.trim()
        pending.append(
            if (block.kind == BlockKind.Paragraph) paragraphPiece(body, isFirst, isLast) else htmlPiece(reopened + body + closing),
        )
    }

    /**
     * 半截 HTML 不以块标签开头就会被当成 markdown 段落：渲染端不认段落里的 <a>，链接会丢，
     * 原本照字面显示的符号也会变成标记。这时套一层 div；纯文字用不着。
     */
    private fun htmlPiece(text: String): String {
        val isHtmlBlock = parseBlocks(text.substringBefore('\n')).blocks.firstOrNull()?.kind == BlockKind.Html
        val isPlain = text.none { it in "<&[]*_`~\\" } && blockMarkerAt(text) == null
        return if (isHtmlBlock || isPlain) text else "<div>$text</div>"
    }

    /** 段落的半截要单独渲染：切口处的换行反斜杠去掉；开头碰巧像列表、标题的加转义 */
    private fun paragraphPiece(text: String, isFirst: Boolean, isLast: Boolean): String {
        val head = if (isFirst) text else escaped(withoutLeadingTags(text.removePrefix("\\\n").trimStart()))
        return if (isLast) head else head.substring(0, endBeforeBreak(head)).trimEnd()
    }

    /**
     * 段落开头独占一行的标签会把后面几行都变成 HTML 块，里面的 markdown 就不渲染了：
     * 剩下的空标签（</kbd>、<br>）去掉，去不掉的在前面垫一个零宽空格。
     */
    private fun withoutLeadingTags(text: String): String {
        val lines = text.split('\n')
        val rest = lines.dropWhile { isEmptyMarkup(it) }
        val startsHtml = rest.size > 1 && parseBlocks(rest.first()).blocks.firstOrNull()?.kind == BlockKind.Html
        val body = if (rest.size == lines.size) text else rest.joinToString("\n").trimStart()
        return if (startsHtml) "\u200B$body" else body
    }

    private fun escaped(text: String): String =
        blockMarkerAt(text)?.let { text.substring(0, it) + "\\" + text.substring(it) } ?: text

    private fun edited(from: Int, to: Int, edits: List<Edit>): String {
        val out = StringBuilder()
        var i = from
        // 一段里可能有几万处改动、几万个切口：从够得着 [from] 的那处开始看，不从头扫
        val first = edits.binarySearch { it.start.compareTo(from) }.let { if (it < 0) maxOf(0, -it - 2) else it }
        for (index in first until edits.size) {
            val edit = edits[index]
            if (edit.end <= i) continue
            if (edit.start >= to) break
            if (edit.start > i) out.append(src, i, edit.start)
            // 切口落在改动中间时，替换的文字只在开头那一侧出一次
            if (edit.start >= from) out.append(edit.replacement)
            i = edit.end
        }
        if (i < to) out.append(src, i, to)
        return out.toString()
    }

    // MARK: 成段

    private fun appendImage(placed: PlacedImage) {
        flushText()
        val image = if (placed.image.link == null) placed.image.copy(link = linkAcross(placed.at)) else placed.image
        val index = indexByUrl.getOrPut(image.url) {
            images += image
            images.lastIndex
        }
        segments += BodySegment.Image(index)
    }

    private fun linkAcross(at: Int): String? {
        val anchor = anchorRanges.containing(at)?.let { anchorAcross[it.start] }
        return anchor?.element?.open?.attribute("href")?.let(urls::link)
    }

    /** 收成一段：掐掉首尾空行，看不见任何东西的不要，补上用到的链接定义 */
    private fun flushText() {
        // 只掐普通空白：不换行空格是空列表项的占位，掐了那一行会变成别的结构
        val lines = pending.toString().trimEnd(*BLANKS)
        pending.clear()
        val firstShown = lines.indexOfFirst { it !in BLANKS }.coerceAtLeast(0)
        val text = lines.substring(lines.lastIndexOf('\n', firstShown) + 1)
        val local = parseBlocks(text)
        if (local.blocks.none(::isVisible)) return
        val missing = referencedLabels(text).mapNotNull { label ->
            tree.definitions[label]?.takeIf { it.destination != local.definitions[label]?.destination }
        }
        // 放在前面：同名定义以先出现的为准，也不会掉进没收尾的代码块里
        val definitions = if (missing.isEmpty()) "" else missing.joinToString("\n", postfix = "\n\n") { it.source }
        segments += BodySegment.Text(definitions + text)
    }

    private fun isVisible(block: Block): Boolean = when (block.kind) {
        BlockKind.Definitions -> false
        BlockKind.Paragraph, BlockKind.Html -> block.leaves.any { !isEmptyMarkup(it.text.text.substring(it.from)) }
        else -> true
    }

    /** 方括号里出现过的已知标签。宁多勿少：多带一条定义什么都不会显示 */
    private fun referencedLabels(text: String): Set<String> {
        if (tree.definitions.isEmpty()) return emptySet()
        val labels = LinkedHashSet<String>()
        var open = -1
        var i = 0
        while (i < text.length) {
            when (text[i]) {
                '\\' -> i++
                '[' -> open = i + 1
                ']' -> {
                    if (open >= 0) normalizeLabel(text.substring(open, i)).takeIf { it in tree.definitions }?.let { labels += it }
                    open = -1
                }
            }
            i++
        }
        return labels
    }
}
