package dev.curator.reader.ui.detail

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

private const val REPO = "https://github.com/o/r"
private const val BLOB = "https://github.com/o/r/blob/HEAD"

/** 正文切图：图拿走以后，文字、结构、链接一样不少。速写的写法见 [describe] */
class BodyTextTest {

    private fun outlineOf(markdown: String) = outlineOf(markdown, REPO)

    // MARK: 切段

    @Test
    fun `没有图、徽章、相对链接时只有一段，树和直接解析的一样`() {
        val bodies = listOf(
            "",
            "\n\n  一段文字  \n\n",
            "# 标题\r\n\r\n- 列表\r\n\r\n<p align=\"center\">居中<br>换行</p>\r\n\r\n[a]: https://example.com\r\n",
            "```\n没收尾的代码 ![x](x.png)\n",
            "- \n- 空的项 [外链](https://example.com) [页内](#a)\n\n| | 甲 |\n|---|---|\n| 乙 | |\n\n<!-- 注 -->\n\n> 引 **粗** <kbd>K</kbd>\\\n> 尾",
        )
        for (body in bodies) assertUntouched(body, parseBody(body, REPO))
    }

    @Test
    fun `段落在图的位置切开，顺序不变`() {
        assertEquals(
            listOf("# 标题 ¶ 前文", "图0", "中间", "图1", "图2", "后文 ¶ 下一段"),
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
        assertEquals(listOf("图0", "- 说明"), outlineOf("![](a.png) - 说明"))
        assertEquals(listOf("图0", "2. 说明"), outlineOf("![](a.png) 2. 说明"))
        assertEquals("容器里也一样", listOf("引(# 说明)", "图0"), outlineOf("> ![](a.png) # 说明"))
    }

    // MARK: 列表、引用、表格、标题

    @Test
    fun `列表里的图排在整个列表后面`() {
        assertEquals(
            listOf("列(一 说明; 二 / 列(三) / 二的第二段)", "图0", "图1", "之后"),
            outlineOf("- 一 ![](a.png) 说明\n- 二\n  - 三 <img src=\"b.png\">\n\n  二的第二段\n\n之后"),
        )
    }

    @Test
    fun `只有图的列表项：后面的段落仍归它`() {
        assertEquals(
            listOf("步骤 ¶ 列(第一步; 第二步)", "图0", "图1"),
            outlineOf("步骤\n1. ![](a.png)\n\n   第一步\n2. 第二步 ![](b.png)"),
        )
    }

    @Test
    fun `只有图的列表项紧跟在文字后面：上一行不会变成标题`() {
        assertEquals(listOf("步骤", "图0"), outlineOf("步骤\n- ![](a.png)"))
    }

    @Test
    fun `引用里的图排在整段引用后面`() {
        assertEquals(
            listOf("引(引文 继续⏎第三行 / 第二段)", "图0", "图1", "之后"),
            outlineOf("> 引文 ![](a.png) 继续\n> ![](b.png)\n> 第三行\n>\n> 第二段\n\n之后"),
        )
    }

    /** 评审发现的回归：图的下一行单独一个 <br> 时，后面的链接和加粗变成了普通文字 */
    @Test
    fun `引用里图后面紧跟 br：链接和加粗还在`() {
        assertEquals(
            listOf("引(看 [文档](https://example.com/d) **重点**)", "图0"),
            outlineOf("> ![](a.png)\n> <br>\n> 看 [文档](https://example.com/d) **重点**"),
        )
    }

    @Test
    fun `表格里的图排在整张表后面`() {
        assertEquals(
            listOf("表(名 | 图 ‖ 甲 |  ‖ 乙 | 注)", "图0", "图1", "之后"),
            outlineOf("| 名 | 图 |\n|---|---|\n| 甲 | ![](a.png) |\n| 乙 | <img src=\"b.png\"> 注 |\n\n之后"),
        )
    }

    /** 评审发现的回归：渲染库不认这种表格，按段落读；切开后各行文字整个消失 */
    @Test
    fun `表格紧跟在文字后面、表头里有图：文字一字不少`() {
        assertEquals(
            listOf("截图：⏎|", "图0", "图1", "|⏎|:-:|:-:|⏎| 首页 | 设置页 |"),
            outlineOf("截图：\n| ![](a.png) | ![](b.png) |\n|:-:|:-:|\n| 首页 | 设置页 |"),
        )
        assertEquals(
            listOf("截图：⏎| 首页 |", "图0", "|⏎|---|---|⏎| 说明一 | 说明二 |"),
            outlineOf("截图：\n| 首页 | ![](b.png) |\n|---|---|\n| 说明一 | 说明二 |"),
        )
    }

    @Test
    fun `HTML 表格中间有空行仍当一整块`() {
        assertEquals(
            listOf("html(<table>\n<tr><td>说明</td></tr>) ¶ html(<tr><td>尾</td></tr>\n</table>)", "图0", "图1", "之后"),
            outlineOf(
                "<table>\n<tr><td><img src=\"a.png\"></td><td>说明</td></tr>\n\n<tr><td><img src=\"b.png\"></td></tr>\n\n" +
                    "<tr><td>尾</td></tr>\n</table>\n\n之后",
            ),
        )
    }

    @Test
    fun `文字里提到没收尾的标签：后面的图不会被推到末尾`() {
        assertEquals(
            listOf("用 <table> 和 <ul> 标签", "图0", "之后"),
            outlineOf("用 <table> 和 <ul> 标签\n\n![](a.png)\n\n之后"),
        )
    }

    @Test
    fun `标题留文字，图跟在后面`() {
        assertEquals(listOf("# 项目名", "图0", "介绍"), outlineOf("# ![](logo.png) 项目名\n\n介绍"))
        assertEquals("只有图的标题不留空壳", listOf("图0", "介绍"), outlineOf("# ![](logo.png)\n\n介绍"))
    }

    // MARK: 摘空的壳

    @Test
    fun `摘空的列表项和表格行列一并去掉`() {
        assertEquals(listOf("列(有字)", "图0", "图1"), outlineOf("- ![](a.png)\n- 有字\n- [![](b.png)](x.md)"))
        assertEquals("整张表只有图", listOf("图0", "图1"), outlineOf("| ![](a.png) | ![](b.png) |\n|---|---|"))
        assertEquals(
            "表头摘空了，下一行提上来：没有格子的表头会让渲染库崩",
            listOf("表(浅色 | 深色)", "图0", "图1"),
            outlineOf("| ![](a.png) | ![](b.png) |\n|:-:|:-:|\n| 浅色 | 深色 |"),
        )
        assertEquals("整列只有图", listOf("表(说明 ‖ 二)", "图0", "图1"), outlineOf("| ![](a.png) | 说明 |\n|---|---|\n| ![](b.png) | 二 |"))
    }

    @Test
    fun `HTML 块切开后两半的文字和链接都在`() {
        assertEquals(
            listOf("html(<p align=\"center\">开头)", "图0", "html(<a href=\"https://example.com\">链接</a><br>结尾</p>)"),
            outlineOf("<p align=\"center\">开头<img src=\"a.png\"><a href=\"https://example.com\">链接</a><br>结尾</p>"),
        )
        assertEquals(
            "带文字的链接和标题不从中间切开",
            listOf("html(<h1>项目</h1>)", "图0", "html(<a href=\"https://example.com\">看这里</a>)", "图1"),
            outlineOf("<h1><img src=\"a.png\"><br>项目</h1><a href=\"https://example.com\"><img src=\"b.png\">看这里</a>"),
        )
    }

    @Test
    fun `去掉图只剩空壳的标签不出段`() {
        assertEquals(
            listOf("图0", "图1", "正文"),
            outlineOf("<p align=\"center\">\n  <a href=\"x.md\"><img src=\"a.png\"></a>\n  <br>\n  <img src=\"b.png\">\n</p>\n\n正文"),
        )
    }

    // MARK: 不算图的

    @Test
    fun `徽章和图标不显示，svgz 换成 alt`() {
        assertEquals(
            listOf("# 标题 ¶ 用 标注 ¶ [标志](https://example.com)", "图0"),
            outlineOf(
                "# 标题\n\n[![CI](https://github.com/o/r/actions/workflows/ci.yml/badge.svg)](https://example.com/ci) ![v](https://img.shields.io/v)\n" +
                    "\n用 ![v](https://img.shields.io/v) 标注\n\n[![标志](logo.svgz)](https://example.com)\n\n![](a.png)",
            ),
        )
        assertEquals(listOf("点 按钮"), outlineOf("点 <img src=\"icon.png\" width=\"16\"> 按钮"))
        assertEquals("alt 里的符号照字面", listOf("html(<p>前 a &lt; b 后</p>)"), outlineOf("<p>前 <img src=\"x.svgz\" alt=\"a &lt; b\"> 后</p>"))
    }

    @Test
    fun `没有图、只有徽章的正文：徽章去掉，全是徽章就没有段`() {
        val badge = "[![CI](https://img.shields.io/x)](https://example.com)"
        assertEquals(listOf("正文文字"), outlineOf("$badge\n\n正文文字"))
        assertEquals(emptyList<String>(), outlineOf(badge))
        assertEquals(emptyList<String>(), outlineOf("<p><img src=\"https://img.shields.io/x\"></p>"))
    }

    // MARK: 链接

    @Test
    fun `相对链接补成完整地址，外链和页内锚点不动`() {
        assertEquals(
            listOf("看 [文档]($BLOB/docs/a.md)、[页内](#x)、[外面](https://example.com/?a=1&b=2) ¶ html(<p><a href=\"$BLOB/b.md?x=1&amp;y=2\">乙</a></p>)"),
            outlineOf("看 [文档](docs/a.md)、[页内](#x)、[外面](https://example.com/?a=1&b=2)\n\n<p><a class='k' href='/b.md?x=1&amp;y=2'>乙</a></p>"),
        )
        assertEquals("别的站点按原页面", listOf("[下一篇](https://example.com/n)"), outlineOf("[下一篇](../n)", "https://example.com/blog/post"))
        assertEquals("没有条目链接就不动", listOf("[文档](a.md)"), outlineOf("[文档](a.md)", null))
    }

    @Test
    fun `切开后每段里的引用式链接仍能解析`() {
        assertEquals(
            listOf("看 [文档](https://example.com/doc)", "图0", "再看 [Doc](https://example.com/doc) 和 [这里](https://example.com/here)", "图1", "没有链接"),
            outlineOf(
                "看 [文档][doc]\n\n![][pic]\n\n再看 [Doc] 和 [这里][here]\n\n![](b.png)\n\n没有链接\n\n" +
                    "[pic]: a.png\n[doc]: https://example.com/doc \"题\"\n[here]: <https://example.com/here>",
            ),
        )
    }

    // MARK: 长正文

    /**
     * 上限：500KB 的正文 10 秒（墙上时间）。正常 1 秒左右；放宽到 10 秒是因为构建机常常满载，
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

    /**
     * 每份写坏的正文同样 500KB、各 10 秒：没收尾的括号、引号、注释、标签都不能让解析反复回头。
     * 其中 <a、<img src="、<!-- 和 _a*![x] 四种是解析器自己慢，到 parseBody 的上限就照字面显示。
     */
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
