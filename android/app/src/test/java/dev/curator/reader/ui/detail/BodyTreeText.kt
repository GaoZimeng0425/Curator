package dev.curator.reader.ui.detail

import com.halilibo.richtext.commonmark.CommonmarkAstNodeParser
import com.halilibo.richtext.markdown.node.AstBlockQuote
import com.halilibo.richtext.markdown.node.AstCode
import com.halilibo.richtext.markdown.node.AstDocument
import com.halilibo.richtext.markdown.node.AstEmphasis
import com.halilibo.richtext.markdown.node.AstFencedCodeBlock
import com.halilibo.richtext.markdown.node.AstHardLineBreak
import com.halilibo.richtext.markdown.node.AstHeading
import com.halilibo.richtext.markdown.node.AstHtmlBlock
import com.halilibo.richtext.markdown.node.AstHtmlInline
import com.halilibo.richtext.markdown.node.AstImage
import com.halilibo.richtext.markdown.node.AstIndentedCodeBlock
import com.halilibo.richtext.markdown.node.AstLink
import com.halilibo.richtext.markdown.node.AstLinkReferenceDefinition
import com.halilibo.richtext.markdown.node.AstListItem
import com.halilibo.richtext.markdown.node.AstNode
import com.halilibo.richtext.markdown.node.AstNodeType
import com.halilibo.richtext.markdown.node.AstOrderedList
import com.halilibo.richtext.markdown.node.AstSoftLineBreak
import com.halilibo.richtext.markdown.node.AstStrongEmphasis
import com.halilibo.richtext.markdown.node.AstTableRoot
import com.halilibo.richtext.markdown.node.AstTableRow
import com.halilibo.richtext.markdown.node.AstText
import com.halilibo.richtext.markdown.node.AstUnorderedList
import org.junit.Assert.assertEquals
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue

/** 正文切完的速写：图是「图<下标>」，文字段见 [describe]。顺带验每棵树能不能交给渲染库画 */
internal fun outlineOf(markdown: String, itemUrl: String?): List<String> = parseBody(markdown, itemUrl).segments.map {
    when (it) {
        is BodySegment.Image -> "图${it.index}"
        is BodySegment.Text -> {
            assertRenderable(it.document)
            describe(it.document)
        }
    }
}

/** 把树写成一行：块之间用「 ¶ 」隔开，列表是 列(甲; 乙)，表格是 表(甲 | 乙 ‖ 丙 | 丁)，换行是 ⏎ */
internal fun describe(node: AstNode): String {
    fun inside(separator: String = "") = 
        node.children().filter { it.type !is AstLinkReferenceDefinition }.joinToString(separator, transform = ::describe)
    return when (val type = node.type) {
        is AstText -> type.literal
        is AstCode -> "代码(${type.literal})"
        is AstFencedCodeBlock -> "代码(${type.literal.trim()})"
        is AstIndentedCodeBlock -> "代码(${type.literal.trim()})"
        is AstHtmlBlock -> "html(${type.literal})"
        is AstHtmlInline -> type.literal
        AstSoftLineBreak -> "⏎"
        AstHardLineBreak -> "⏎⏎"
        is AstStrongEmphasis -> "**${inside()}**"
        is AstEmphasis -> "*${inside()}*"
        is AstLink -> "[${inside()}](${type.destination})"
        is AstHeading -> "#".repeat(type.level) + " " + inside()
        is AstOrderedList, is AstUnorderedList -> "列(${inside("; ")})"
        AstListItem -> inside(" / ")
        AstBlockQuote -> "引(${inside(" / ")})"
        AstTableRoot -> rowsOf(node).joinToString(" ‖ ", "表(", ")") { row -> row.children().joinToString(" | ", transform = ::describe) }
        AstDocument -> inside(" ¶ ")
        else -> inside()
    }
}

private fun rowsOf(table: AstNode): List<AstNode> = table.children().flatMap { it.children() }.filter { it.type == AstTableRow }

private fun assertRenderable(node: AstNode) {
    assertTrue("还有图没摘掉", node.type !is AstImage)
    val children = node.children()
    children.forEachIndexed { i, child ->
        assertSame("parent", node, child.links.parent)
        assertSame("previous", children.getOrNull(i - 1), child.links.previous)
        assertRenderable(child)
    }
    assertSame("lastChild", children.lastOrNull(), node.links.lastChild)
    if (node.type == AstTableRoot) {
        // 渲染库的 SimpleTableLayout 会 check 每行格子数相同，不同就崩
        val sizes = rowsOf(node).map { it.children().size }.distinct()
        assertTrue("每行格子数 $sizes", sizes.size == 1 && sizes.single() > 0)
    }
}

/** 切完只有一段，而且和渲染库直接解析原文得到的树一样。AstNode 的 equals 比的是指针，只能自己走一遍 */
internal fun assertUntouched(markdown: String, content: BodyContent) {
    fun flat(node: AstNode, depth: Int = 0): List<Pair<Int, AstNodeType>> =
        listOf(depth to node.type) + node.children().flatMap { flat(it, depth + 1) }
    assertEquals(markdown, emptyList<BodyImage>(), content.images)
    val document = (content.segments.single() as BodySegment.Text).document
    assertRenderable(document)
    assertEquals(markdown, flat(CommonmarkAstNodeParser().parse(markdown)), flat(document))
}
