package dev.curator.reader.ui.detail

import com.halilibo.richtext.commonmark.CommonMarkdownParseOptions
import com.halilibo.richtext.commonmark.CommonmarkAstNodeParser
import com.halilibo.richtext.markdown.node.AstDocument
import com.halilibo.richtext.markdown.node.AstHeading
import com.halilibo.richtext.markdown.node.AstHtmlBlock
import com.halilibo.richtext.markdown.node.AstHtmlInline
import com.halilibo.richtext.markdown.node.AstImage
import com.halilibo.richtext.markdown.node.AstLink
import com.halilibo.richtext.markdown.node.AstNode
import com.halilibo.richtext.markdown.node.AstNodeType
import com.halilibo.richtext.markdown.node.AstParagraph
import com.halilibo.richtext.markdown.node.AstTableCell
import com.halilibo.richtext.markdown.node.AstTableRoot
import dev.curator.reader.ui.common.ShownSize
import java.util.concurrent.ExecutionException
import java.util.concurrent.FutureTask
import java.util.concurrent.TimeUnit
import java.util.concurrent.TimeoutException

/**
 * 正文里的一张图；[darkUrl] 只在正文分别给了深浅两张时才有，[link] 是点它要去的地方，
 * [shown] 是 <img> 写明的显示大小。
 */
data class BodyImage(
    val url: String,
    val darkUrl: String? = null,
    val caption: String? = null,
    val link: String? = null,
    val shown: ShownSize? = null,
)

/** 正文按顺序切成的一段 */
sealed interface BodySegment {
    /** 根是 AstDocument，直接交给渲染库的 BasicMarkdown；里面不会再有图 */
    class Text(val document: AstNode) : BodySegment

    /** [BodyContent.images] 里的下标 */
    data class Image(val index: Int) : BodySegment
}

/** [images] 里同一个地址只有一张，图注和链接以首次出现的为准 */
data class BodyContent(val segments: List<BodySegment>, val images: List<BodyImage>)

/** 解析器对兄弟节点一层层递归，几百 KB 的正文在普通线程上会爆栈 */
private const val PARSE_STACK_BYTES = 64L shl 20

/** 解析器遇到成片没收尾的 <a、<!-- 是平方级的；正常的 500KB 不到 1 秒 */
private const val PARSE_LIMIT_SECONDS = 8L

/**
 * 把正文切成文字和图。长正文要几百毫秒，别在主线程上调。
 *
 * 图从文字里摘出来：段落在图的位置切开，列表、引用、表格、标题里的图排在那一整块后面。
 * 徽章、头像和小图标不显示，.svgz 和补不出地址的图换成它的 alt；摘空的段落、列表项、表格行列一并去掉，
 * 所以整篇只有徽章时没有任何段。相对链接补成完整地址。
 * 读不出来的（爆栈、超时）照字面显示，不会让详情页打不开。
 */
fun parseBody(markdown: String, itemUrl: String?): BodyContent {
    val task = FutureTask {
        BodyBuilder(itemUrl).build(CommonmarkAstNodeParser(CommonMarkdownParseOptions.Default).parse(markdown))
    }
    Thread(null, task, "parse-body", PARSE_STACK_BYTES).apply { isDaemon = true }.start()
    return try {
        task.get(PARSE_LIMIT_SECONDS, TimeUnit.SECONDS)
    } catch (_: TimeoutException) {
        literalContent(markdown)
    } catch (e: ExecutionException) {
        if (e.cause is StackOverflowError) literalContent(markdown) else throw e
    }
}

private fun literalContent(markdown: String): BodyContent {
    val paragraphs = markdown.split("\n\n").mapNotNull(::textNode).map { astNode(AstParagraph, listOf(it)) }
    return BodyContent(listOf(BodySegment.Text(astNode(AstDocument, paragraphs))), emptyList())
}

/** [forDark]：GitHub 的 #gh-dark-mode-only 是 true，#gh-light-mode-only 是 false，没写是 null */
private class FoundImage(val image: BodyImage, val forDark: Boolean?)

private class BodyBuilder(itemUrl: String?) {
    private val urls = BodyUrls(itemUrl)
    private val segments = ArrayList<BodySegment>()
    private val images = ArrayList<BodyImage>()
    private val indexByUrl = HashMap<String, Int>()

    /** 只给深色或只给浅色的一张，等着看紧挨着的下一张是不是另一半 */
    private var half: FoundImage? = null

    /** 还没成段的块 */
    private val blocks = ArrayList<AstNode>()

    /** 摘下来了、还没到能放的地方的图 */
    private val held = ArrayList<FoundImage>()

    /** 开着的 HTML 标签。跨块保留：<a>、<table> 里有空行就会分成好几块 */
    private val open = ArrayList<HtmlToken>()

    /** 当前 <picture> 里按深浅写的地址，键是「给深色用」 */
    private val themed = HashMap<Boolean, String>()

    /** 上方最近的标题 */
    private var heading: String? = null

    /** 动过几处；前后一比就知道一个节点里面变没变，没变的原样留着 */
    private var changes = 0

    fun build(document: AstNode): BodyContent {
        for (block in document.children()) {
            val openBefore = open.size
            when (val type = block.type) {
                AstParagraph -> rebuildParagraph(block)
                is AstHtmlBlock -> rebuildHtml(block, type.literal, canCut = true) { blocks += it }
                else -> rebuild(block)?.let { blocks += it }
            }
            // 行内没收尾的标签（正文里提到 <table>）管不到后面的块；HTML 块里的才跨块
            if (block.type !is AstHtmlBlock && open.size > openBefore) open.subList(openBefore, open.size).clear()
            if (open.none { it.name in HTML_CONTAINERS }) placeHeld()
        }
        placeHeld()
        flush(evenIfBlank = changes == 0)
        settleHalf()
        return BodyContent(segments, images)
    }

    // MARK: 摘图

    /** 摘掉图、补全链接之后的节点，摘空了返回 null。[link] 是外面那层 markdown 链接 */
    private fun rebuild(node: AstNode, link: String? = null): AstNode? {
        val before = changes
        return when (val type = node.type) {
            is AstImage -> textNode(take(listOf(type.destination), plainText(node), link))
            is AstHtmlInline -> {
                val replacement = htmlTokens(type.literal).singleOrNull()?.let { visit(it, link) }
                if (replacement == null) node else textNode(replacement)
            }
            is AstHtmlBlock -> {
                var rest: AstNode? = null
                rebuildHtml(node, type.literal, canCut = false) { rest = it }
                rest
            }
            is AstLink -> {
                val target = urls.link(type.destination)
                val children = node.children().mapNotNull { rebuild(it, target) }
                assemble(type.copy(destination = target ?: type.destination), children, before)
            }
            else -> {
                if (type is AstHeading) heading = plainText(node).ifEmpty { heading }
                assemble(type, node.children().mapNotNull { rebuild(it, link) }, before)
            }
        }
    }

    private fun assemble(type: AstNodeType, children: List<AstNode>, before: Int): AstNode? {
        if (changes == before) return astNode(type, children)
        val kept = if (type == AstTableRoot) tidyTable(children) else tidy(children)
        // 空格子先留着，对齐靠它；整行整列都空了由 tidyTable 去掉
        return if (type is AstTableCell || kept.any(::isShown)) astNode(type, kept) else null
    }

    /** 顶层段落：在图的位置切开 */
    private fun rebuildParagraph(node: AstNode) {
        val before = changes
        var run = ArrayList<AstNode>()
        for (child in node.children()) {
            rebuild(child)?.let { run += it }
            if (canPlaceHere()) {
                assemble(node.type, run, before)?.let { blocks += it }
                placeHeld()
                run = ArrayList()
            }
        }
        assemble(node.type, run, before)?.let { blocks += it }
    }

    private fun rebuildHtml(node: AstNode, literal: String, canCut: Boolean, emit: (AstNode) -> Unit) {
        val before = changes
        val tokens = htmlTokens(literal)
        var piece = ArrayList<HtmlToken>()
        tokens.forEachIndexed { i, token ->
            if (token.name in HTML_HEADINGS && !token.isClosing) heading = headingText(tokens, i).ifEmpty { heading }
            val replacement = visit(token)
            piece.append(if (replacement != null) HtmlToken(escapeHtml(replacement)) else withFullLink(token))
            if (canCut && canPlaceHere()) {
                htmlOf(piece)?.let { emit(astNode(AstHtmlBlock(it))) }
                placeHeld()
                piece = ArrayList()
            }
        }
        if (changes == before) emit(node) else htmlOf(piece)?.let { emit(astNode(AstHtmlBlock(it))) }
    }

    private fun withFullLink(token: HtmlToken): HtmlToken {
        val href = if (token.name == "a") token.attribute("href") else null
        val target = href?.let(urls::link)
        if (target == null || target == href.trim()) return token
        changes++
        return HtmlToken("<a href=\"${escapeHtml(target)}\">", "a")
    }

    /** 走过一个 HTML 标签。<img> 返回顶替它的文字（见 [take]），其他返回 null */
    private fun visit(tag: HtmlToken, link: String? = null): String? {
        if (tag.name == "picture") themed.clear()
        if (tag.isClosing) {
            val at = open.indexOfLast { it.name == tag.name }
            if (at >= 0) open.subList(at, open.size).clear()
            return null
        }
        if (tag.name == "img" && open.none { it.name in HTML_CODE }) {
            val sources = listOfNotNull(themed[false], tag.attribute("src") ?: firstOfSrcset(tag))
            return take(sources, collapseSpaces(tag.attribute("alt").orEmpty()), link, themed[true], shownSizeOf(tag))
        }
        val theme = if (tag.name == "source") themeOf(tag) else null
        if (theme != null && open.any { it.name == "picture" }) themed.putIfAbsent(theme, firstOfSrcset(tag))
        val isOpening = !tag.isText && tag.name !in HTML_VOID && !tag.literal.endsWith("/>")
        if (isOpening && open.size < MAX_OPEN_TAGS) open += tag
        return null
    }

    /** 摘下一张图，返回顶替它的文字：算图的、徽章、头像和图标是空串，用不了的（.svgz、补不出地址）是 [alt] */
    private fun take(
        sources: List<String>, alt: String, link: String?, dark: String? = null, shown: ShownSize? = null,
    ): String {
        changes++
        val addresses = sources.map(urls::image)
        if (isIcon(shown) || ImageAddress.Hidden in addresses) return ""
        val address = addresses.firstNotNullOfOrNull { it as? ImageAddress.Usable } ?: return alt
        val image = BodyImage(
            url = address.url,
            darkUrl = (dark?.let(urls::image) as? ImageAddress.Usable)?.url,
            caption = meaningfulAlt(alt, sources) ?: heading,
            link = link ?: open.lastOrNull { it.name == "a" }?.attribute("href")?.let(urls::link),
            shown = shown,
        )
        held += FoundImage(image, address.forDark)
        return ""
    }

    // MARK: 成段

    /** 有图等着，而且没有卡在表格、标题、带文字的链接这类不能切开的标签里 */
    private fun canPlaceHere() = held.isNotEmpty() && open.all { it.name in HTML_WRAPPERS }

    private fun placeHeld() {
        if (held.isEmpty()) return
        // 在这里切开也算动过：剩下的半截不能再当成没变的整块
        changes++
        held.forEach(::place)
        held.clear()
    }

    private fun place(found: FoundImage) {
        flush()
        val other = half
        if (other != null && found.forDark != null && found.forDark != other.forDark) {
            half = null
            val (light, dark) = if (found.forDark) other.image to found.image else found.image to other.image
            register(light.copy(darkUrl = dark.url, link = light.link ?: dark.link, shown = largerOf(light.shown, dark.shown)))
            return
        }
        settleHalf()
        if (found.forDark == null) register(found.image) else half = found
    }

    /** 没等到另一半，就当普通的一张 */
    private fun settleHalf() {
        half?.let { register(it.image) }
        half = null
    }

    /** 同一地址只登记一次，先来的图注和链接为准；后来才给出的深色地址补上，写明的大小取大的 */
    private fun register(image: BodyImage) {
        val index = indexByUrl.getOrPut(image.url) {
            images += image
            images.lastIndex
        }
        val known = images[index]
        images[index] = known.copy(darkUrl = known.darkUrl ?: image.darkUrl, shown = largerOf(known.shown, image.shown))
        segments += BodySegment.Image(index)
    }

    private fun flush(evenIfBlank: Boolean = false) {
        if (evenIfBlank || blocks.any(::isShown)) {
            settleHalf()
            segments += BodySegment.Text(astNode(AstDocument, blocks.toList()))
        }
        blocks.clear()
    }
}

// MARK: HTML 标签

/** 写空行也算一整块的，图排在它后面 */
private val HTML_CONTAINERS = setOf("table", "ul", "ol", "dl", "blockquote")

/** 只管排版的外壳，可以从中间切开 */
private val HTML_WRAPPERS = setOf("p", "div", "center", "section", "article", "main", "header", "footer", "figure", "details")

private val HTML_HEADINGS = setOf("h1", "h2", "h3", "h4", "h5", "h6")
private val HTML_CODE = setOf("pre", "code")
private val HTML_VOID = setOf("br", "hr", "img", "input", "source", "wbr", "col", "link", "meta", "embed", "area", "track")

/** 正常正文嵌套不到十层；封顶是为了写坏的输入不拖慢解析 */
private const val MAX_OPEN_TAGS = 64
private const val MAX_HEADING_TOKENS = 100

/** 写明的宽或高小于它就是图标或头像（赞助者头像常写 60）。没写明的，加载回来按原图大小另筛，见 PictureDecoder */
private const val MIN_SHOWN_SIZE = 64.0

private fun headingText(tokens: List<HtmlToken>, at: Int): String {
    val inside = tokens.subList(at + 1, minOf(tokens.size, at + 1 + MAX_HEADING_TOKENS)).takeWhile { it.name != tokens[at].name }
    return collapseSpaces(inside.joinToString("") { if (it.isText) decodeEntities(it.literal) else if (it.name == "br") " " else "" })
}

/** media="(prefers-color-scheme: dark)" → true，light → false，没写 → null */
private fun themeOf(source: HtmlToken): Boolean? {
    val scheme = source.attribute("media").orEmpty().lowercase().substringAfter("prefers-color-scheme", "").trimStart(' ', ':')
    return if (scheme.startsWith("dark")) true else if (scheme.startsWith("light")) false else null
}

/** "a.png 1x, b.png 2x" 取第一个地址 */
private fun firstOfSrcset(tag: HtmlToken): String =
    tag.attribute("srcset").orEmpty().trim().takeWhile { !it.isWhitespace() }.trimEnd(',')

/** <img> 写明的宽高；属性和 style 都写了取小的。"40"、"40px" 算写明；百分比说不准实际大小，不算 */
private fun shownSizeOf(image: HtmlToken): ShownSize? {
    val style = image.attribute("style").orEmpty().split(';')
        .associate { it.substringBefore(':').trim().lowercase() to it.substringAfter(':', "") }
    fun side(name: String) = listOfNotNull(image.attribute(name), style[name])
        .mapNotNull { it.trim().lowercase().removeSuffix("px").trim().toDoubleOrNull() }.minOrNull()
    return ShownSize(side("width"), side("height")).takeIf { it.width != null || it.height != null }
}

private fun isIcon(shown: ShownSize?): Boolean =
    listOfNotNull(shown?.width, shown?.height).any { it < MIN_SHOWN_SIZE }

private fun largerOf(a: ShownSize?, b: ShownSize?): ShownSize? = a?.orLarger(b) ?: b

/** 有意义的图注：空的、只是文件名或地址的不算 */
private fun meaningfulAlt(alt: String, sources: List<String>): String? {
    val files = sources.map { it.substringBefore('?').substringBefore('#').substringAfterLast('/').replace("%20", " ") }
    return when {
        alt.isEmpty() || alt in sources || alt in files -> null
        alt.startsWith("http://") || alt.startsWith("https://") || hasImageExtension(alt) -> null
        // 和文件名去掉扩展名一模一样的英文，多半是工具自动填的；中文文件名是人起的，留着
        alt.all { it.code < 0x80 } && files.any { it.substringBeforeLast('.') == alt } -> null
        // 往 GitHub 里粘贴截图时自动填的占位
        alt.equals("image", ignoreCase = true) || alt.equals("img", ignoreCase = true) -> null
        else -> alt
    }
}
