package dev.curator.reader.ui.detail

import com.halilibo.richtext.markdown.node.AstCode
import com.halilibo.richtext.markdown.node.AstFencedCodeBlock
import com.halilibo.richtext.markdown.node.AstHardLineBreak
import com.halilibo.richtext.markdown.node.AstHtmlBlock
import com.halilibo.richtext.markdown.node.AstHtmlInline
import com.halilibo.richtext.markdown.node.AstImage
import com.halilibo.richtext.markdown.node.AstIndentedCodeBlock
import com.halilibo.richtext.markdown.node.AstLinkReferenceDefinition
import com.halilibo.richtext.markdown.node.AstNode
import com.halilibo.richtext.markdown.node.AstNodeLinks
import com.halilibo.richtext.markdown.node.AstNodeType
import com.halilibo.richtext.markdown.node.AstSoftLineBreak
import com.halilibo.richtext.markdown.node.AstTableBody
import com.halilibo.richtext.markdown.node.AstTableHeader
import com.halilibo.richtext.markdown.node.AstTableRow
import com.halilibo.richtext.markdown.node.AstText
import com.halilibo.richtext.markdown.node.AstThematicBreak

// 渲染库语法树上的小工具。渲染时正着、倒着都会走，所以换孩子一律经 astNode 重接全部指针。

internal fun AstNode.children(): List<AstNode> = generateSequence(links.firstChild) { it.links.next }.toList()

internal fun astNode(type: AstNodeType, children: List<AstNode> = emptyList()): AstNode {
    val node = AstNode(type, AstNodeLinks(firstChild = children.firstOrNull(), lastChild = children.lastOrNull()))
    children.forEachIndexed { i, child ->
        child.links.parent = node
        child.links.previous = children.getOrNull(i - 1)
        child.links.next = children.getOrNull(i + 1)
    }
    return node
}

/** 空文字不留节点 */
internal fun textNode(text: String): AstNode? = if (text.isEmpty()) null else astNode(AstText(text))

/** 节点里的文字（标题、alt）；图的 alt 不算标题的文字 */
internal fun plainText(node: AstNode): String {
    val out = StringBuilder()
    fun read(parent: AstNode): Unit = parent.children().forEach { child ->
        when (val type = child.type) {
            is AstText -> out.append(type.literal)
            is AstCode -> out.append(type.literal)
            AstSoftLineBreak, AstHardLineBreak -> out.append(' ')
            is AstImage -> Unit
            else -> read(child)
        }
    }
    read(node)
    return collapseSpaces(out.toString())
}

/** 画出来看得见。只看一层：摘空的节点当场就去掉了，还有孩子的就是有内容 */
internal fun isShown(node: AstNode): Boolean = when (val type = node.type) {
    // 图之间剩下的「|」是分隔用的，不算内容
    is AstText -> type.literal.any { !it.isWhitespace() && it != '|' }
    is AstHtmlBlock -> htmlTokens(type.literal).any { it.isShown }
    AstSoftLineBreak, AstHardLineBreak, is AstHtmlInline, is AstLinkReferenceDefinition -> false
    is AstCode, is AstFencedCodeBlock, is AstIndentedCodeBlock, AstThematicBreak -> true
    else -> node.links.firstChild != null
}

private fun isBreak(type: AstNodeType?) = type == AstSoftLineBreak || type == AstHardLineBreak

/** 摘掉东西之后收拾空白：连着的空格和换行并成一个，头尾的去掉。行内 HTML 标签渲染库不画，一并略过 */
internal fun tidy(children: List<AstNode>): List<AstNode> {
    val out = ArrayList<AstNode>()
    fun trimEnd() {
        val text = (out.lastOrNull()?.type as? AstText)?.literal ?: return
        out.removeAt(out.lastIndex)
        textNode(text.trimEnd())?.let { out += it }
    }
    for (child in children) {
        val type = child.type
        val last = out.lastOrNull()?.type
        val isLineStart = last == null || isBreak(last)
        when {
            type is AstHtmlInline -> Unit
            isBreak(type) -> if (!isLineStart) {
                trimEnd()
                out += child
            }
            type is AstText -> {
                val isAfterSpace = isLineStart || (last is AstText && last.literal.last().isWhitespace())
                textNode(if (isAfterSpace) type.literal.trimStart() else type.literal)?.let { out += it }
            }
            else -> out += child
        }
    }
    if (isBreak(out.lastOrNull()?.type)) out.removeAt(out.lastIndex)
    trimEnd()
    return out
}

/**
 * 去掉表格里摘空的行和列。表头空了就把下一行提上来：
 * 渲染库要求每行格子数相同（SimpleTableLayout 里的 check），留一个没有格子的表头会崩。
 */
internal fun tidyTable(parts: List<AstNode>): List<AstNode> {
    val rows = parts.flatMap { it.children() }.map { it.children() }.filter { it.any(::isShown) }
    val columns = rows.firstOrNull().orEmpty().indices.filter { column -> rows.any { isShown(it[column]) } }
    val kept = rows.map { row -> astNode(AstTableRow, columns.map { row[it] }) }
    if (kept.isEmpty()) return emptyList()
    return listOf(astNode(AstTableHeader, kept.take(1)), astNode(AstTableBody, kept.drop(1)))
}
