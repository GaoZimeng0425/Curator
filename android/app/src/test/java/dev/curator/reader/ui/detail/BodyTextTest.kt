package dev.curator.reader.ui.detail

import com.halilibo.richtext.commonmark.CommonmarkAstNodeParser
import com.halilibo.richtext.markdown.node.AstCode
import com.halilibo.richtext.markdown.node.AstHeading
import com.halilibo.richtext.markdown.node.AstLink
import com.halilibo.richtext.markdown.node.AstListItem
import com.halilibo.richtext.markdown.node.AstNode
import com.halilibo.richtext.markdown.node.AstText
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

private const val REPO = "https://github.com/o/r"

/** 正文切图：图拿走以后，文字、结构、链接一样不少。结构用界面渲染时的同一个解析器验 */
class BodyTextTest {

    /** 段落列表的速写：文字段是原文，图是「图<下标>」 */
    private fun outlineOf(markdown: String): List<String> = parseBody(markdown, REPO).segments.map {
        when (it) {
            is BodySegment.Text -> it.markdown
            is BodySegment.Image -> "图${it.index}"
        }
    }

    private fun nodesOf(markdown: String): List<AstNode> {
        fun walk(node: AstNode): List<AstNode> =
            listOf(node) + generateSequence(node.links.firstChild) { it.links.next }.flatMap(::walk)
        return walk(CommonmarkAstNodeParser().parse(markdown))
    }

    private fun shownText(nodes: List<AstNode>): String = nodes.joinToString("") { node ->
        when (val type = node.type) {
            is AstText -> type.literal
            is AstCode -> type.literal
            else -> ""
        }
    }.filterNot { it.isWhitespace() }

    // MARK: 切段

    @Test
    fun `没有图时原样返回一段`() {
        val bodies = listOf(
            "",
            "\n\n  一段文字  \n\n",
            "# 标题\r\n\r\n- 列表\r\n\r\n<p align=\"center\">居中<br>换行</p>\r\n\r\n[a]: https://example.com\r\n",
            "```\n没收尾的代码 ![x](x.png)\n",
        )
        for (body in bodies) {
            assertEquals(BodyContent(listOf(BodySegment.Text(body)), emptyList()), parseBody(body, REPO))
        }
    }

    @Test
    fun `段落在图的位置切开，顺序不变`() {
        assertEquals(
            listOf("# 标题\n\n前文", "图0", "中间", "图1", "图2", "后文\n\n下一段"),
            outlineOf("# 标题\n\n前文 ![](a.png) 中间\n![](b.png)\n![](c.png)\n后文\n\n下一段"),
        )
    }

    @Test
    fun `强调和带文字的链接不从中间切开`() {
        assertEquals(listOf("**粗 体**", "图0", "后文"), outlineOf("**粗 ![](a.png) 体** 后文"))
        assertEquals(listOf("[看这里](https://example.com)", "图0", "后文"), outlineOf("[![](a.png) 看这里](https://example.com) 后文"))
        assertEquals("外壳里只有图就跟着图走", listOf("前", "图0", "后"), outlineOf("前 **[![](a.png)](b.md)** 后"))
    }

    @Test
    fun `切口后碰巧像列表或标题的文字仍是文字`() {
        assertEquals(listOf("图0", "\\- 说明"), outlineOf("![](a.png) - 说明"))
        assertEquals(listOf("图0", "2\\. 说明"), outlineOf("![](a.png) 2. 说明"))
        assertEquals("容器里也一样", listOf("> \\# 说明", "图0"), outlineOf("> ![](a.png) # 说明"))
    }

    // MARK: 列表、引用、表格、标题

    @Test
    fun `列表里的图排在整个列表后面`() {
        assertEquals(
            listOf("- 一 说明\n- 二\n  - 三\n\n  二的第二段", "图0", "图1", "之后"),
            outlineOf("- 一 ![](a.png) 说明\n- 二\n  - 三 <img src=\"b.png\">\n\n  二的第二段\n\n之后"),
        )
    }

    @Test
    fun `只有图的列表项：后面的段落仍归它`() {
        val outline = outlineOf("步骤\n1. ![](a.png)\n\n   第一步\n2. 第二步 ![](b.png)")
        assertEquals(listOf("图0", "图1"), outline.drop(1))
        val nodes = nodesOf(outline.first())
        val items = nodes.filter { it.type is AstListItem }
        assertEquals(listOf("第一步", "第二步"), items.map { item -> shownText(nodesUnder(item)) })
    }

    @Test
    fun `只有图的列表项紧跟在文字后面：上一行不会变成标题`() {
        val outline = outlineOf("步骤\n- ![](a.png)")
        assertEquals("图0", outline.last())
        val nodes = nodesOf(outline.first())
        assertEquals("步骤", shownText(nodes))
        assertEquals(1, nodes.count { it.type is AstListItem })
        assertTrue(nodes.none { it.type is AstHeading })
    }

    private fun nodesUnder(node: AstNode): List<AstNode> =
        generateSequence(node.links.firstChild) { it.links.next }.flatMap { sequenceOf(it) + nodesUnder(it) }.toList()

    @Test
    fun `引用里的图排在整段引用后面`() {
        assertEquals(
            listOf("> 引文 继续\n> 第三行\n>\n> 第二段", "图0", "图1", "之后"),
            outlineOf("> 引文 ![](a.png) 继续\n> ![](b.png)\n> 第三行\n>\n> 第二段\n\n之后"),
        )
    }

    @Test
    fun `表格里的图排在整张表后面`() {
        assertEquals(
            listOf("| 名 | 图 |\n|---|---|\n| 甲 | |\n| 乙 | 注 |", "图0", "图1", "之后"),
            outlineOf("| 名 | 图 |\n|---|---|\n| 甲 | ![](a.png) |\n| 乙 | <img src=\"b.png\"> 注 |\n\n之后"),
        )
    }

    @Test
    fun `HTML 表格中间有空行仍当一整块`() {
        assertEquals(
            listOf("<table>\n<tr><td></td><td>说明</td></tr>\n\n<tr><td></td></tr>\n</table>", "图0", "图1", "之后"),
            outlineOf("<table>\n<tr><td><img src=\"a.png\"></td><td>说明</td></tr>\n\n<tr><td><img src=\"b.png\"></td></tr>\n</table>\n\n之后"),
        )
    }

    @Test
    fun `标题留文字，图跟在后面`() {
        assertEquals(listOf("# 项目名", "图0", "介绍"), outlineOf("# ![](logo.png) 项目名\n\n介绍"))
        assertEquals("只有图的标题不留空壳", listOf("图0", "介绍"), outlineOf("# ![](logo.png)\n\n介绍"))
    }

    // MARK: HTML 块

    @Test
    fun `HTML 块切开后两半都完整，链接还在`() {
        assertEquals(
            listOf(
                "<p align=\"center\">开头</p>",
                "图0",
                "<p align=\"center\"><a href=\"https://example.com\">链接</a><br>结尾</p>",
            ),
            outlineOf("<p align=\"center\">开头<img src=\"a.png\"><a href=\"https://example.com\">链接</a><br>结尾</p>"),
        )
    }

    @Test
    fun `去掉图只剩空壳的标签不出段`() {
        assertEquals(
            listOf("图0", "图1", "正文"),
            outlineOf("<p align=\"center\">\n  <a href=\"x.md\"><img src=\"a.png\"></a>\n  <br>\n  <img src=\"b.png\">\n</p>\n\n正文"),
        )
    }

    // MARK: 不算图的留在文字里

    @Test
    fun `不算图的原文留着，只剩徽章的行去掉`() {
        assertEquals(
            listOf("# 标题\n\n\n\n用 ![v](https://img.shields.io/v) 标注\n\n[![标志](logo.svg)](https://example.com)", "图0"),
            outlineOf(
                "# 标题\n\n[![CI](https://github.com/o/r/actions/workflows/ci.yml/badge.svg)](https://example.com/ci) ![v](https://img.shields.io/v)\n" +
                    "\n用 ![v](https://img.shields.io/v) 标注\n\n[![标志](logo.svg)](https://example.com)\n\n![](a.png)",
            ),
        )
    }

    // MARK: 引用式链接

    @Test
    fun `切开后每段里的引用式链接仍能解析`() {
        val outline = outlineOf(
            "看 [文档][doc]\n\n![][pic]\n\n再看 [Doc] 和 [这里][here]\n\n![](b.png)\n\n没有链接\n\n" +
                "[pic]: a.png\n[doc]: https://example.com/doc \"题\"\n[here]: <https://example.com/here>",
        )
        fun linksOf(markdown: String) = nodesOf(markdown).mapNotNull { (it.type as? AstLink)?.destination }
        assertEquals(listOf("图0", "图1"), listOf(outline[1], outline[3]))
        assertEquals(listOf("https://example.com/doc"), linksOf(outline[0]))
        assertEquals(listOf("https://example.com/doc", "https://example.com/here"), linksOf(outline[2]))
        assertEquals("定义本身不显示出来", "看文档", shownText(nodesOf(outline[0])))
    }

    // MARK: 长正文

    /**
     * 上限：500KB 的正文 10 秒（墙上时间）。正常 0.4 秒左右；放宽到 10 秒是因为构建机常常满载，
     * 而平方级的写法在这个长度要跑几分钟，照样拦得住。
     */
    @Test(timeout = LIMIT_MS)
    fun `500KB 正常正文 10 秒内解析完`() {
        val section = "## 一节\n\n一段**文字**，带 [链接](docs/a.md) 和 `代码`。\n![图](img/a.png)\n\n" +
            "<p align=\"center\"><img src=\"b.png\" width=\"600\"></p>\n\n- 列表 ![c](c.png)\n  - 里层\n\n" +
            "| 甲 | 乙 |\n|---|---|\n| ![d](d.png) | 文 |\n\n```sh\n![no](no.png)\n```\n\n"
        val content = parseBody(halfMegabyteOf(section), REPO)
        assertEquals(listOf("a", "b", "c", "d"), content.images.map { it.url.substringAfterLast('/').removeSuffix(".png") })
    }

    /** 每份写坏的正文同样 500KB、各 10 秒：没收尾的括号、引号、注释、标签都不能让解析反复回头 */
    @Test(timeout = LIMIT_MS * 16)
    fun `500KB 写坏的正文每份 10 秒内解析完`() {
        val broken = listOf(
            "[", "![", "[a](", "![a](b \"", "<a ", "<img src=\"", "x <!--", "`a", "*a_", "> ", "- ", "  - a\n",
            "<b><img src=a.png>", "_a*![x](x.png)", "<table>\n\n![a](b.png)\n\n", "&nbsp;![a](b.png)",
        )
        for (unit in broken) {
            val started = System.nanoTime()
            val segments = parseBody(halfMegabyteOf(unit), REPO).segments
            val elapsed = (System.nanoTime() - started) / 1_000_000
            assertTrue("「$unit」用了 $elapsed 毫秒", elapsed < LIMIT_MS)
            assertTrue("「$unit」没有输出", segments.isNotEmpty())
        }
    }

    private fun halfMegabyteOf(unit: String): String = unit.repeat(500_000 / unit.length + 1)

    private companion object {
        const val LIMIT_MS = 10_000L
    }
}
