package dev.curator.reader.ui.common

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** 网上来的 SVG：多大算能看的图，哪些不画 */
class SvgFileTest {
    private fun read(svg: String) = readSvg(svg.toByteArray())

    private fun sizeOf(attributes: String) = read("<svg $attributes><path d=\"M0 0\"/></svg>")?.size

    private fun isPicture(attributes: String, shown: ShownSize? = null) = sizeOf(attributes)!!.isPicture(shown)

    // MARK: 自己写的大小

    @Test
    fun `写了宽高就用宽高，不看 viewBox`() {
        assertEquals(SvgSize(120.0, 20.0), sizeOf("width=\"120\" height=\"20\" viewBox=\"0 0 1200 200\""))
        assertEquals("单引号、换行、单位", SvgSize(96.0, 48.0), sizeOf("\n width='1in'\n height = '36pt'"))
    }

    @Test
    fun `没写宽高、写的是百分比或 em：用 viewBox`() {
        assertEquals(SvgSize(800.0, 400.5), sizeOf("viewBox=\"0 0 800 400.5\""))
        assertEquals("逗号和负的起点", SvgSize(24.0, 32.0), sizeOf("viewBox=\"-1,-1,24,32\""))
        assertEquals(SvgSize(24.0, 24.0), sizeOf("width=\"100%\" height=\"1em\" viewBox=\"0 0 24 24\""))
    }

    @Test
    fun `只写了一边：另一边按 viewBox 的比例算`() {
        assertEquals(SvgSize(300.0, 150.0), sizeOf("width=\"300\" viewBox=\"0 0 20 10\""))
        assertEquals(SvgSize(60.0, 30.0), sizeOf("height=\"30\" viewBox=\"0 0 20 10\""))
        assertEquals("没有 viewBox 就不知道", SvgSize(300.0, null), sizeOf("width=\"300\""))
    }

    @Test
    fun `都没写或写坏了：没有大小`() {
        assertEquals(SvgSize(null, null), sizeOf("xmlns=\"http://www.w3.org/2000/svg\""))
        assertEquals(SvgSize(null, null), sizeOf("width=\"auto\" height=\"0\" viewBox=\"0 0 0 10\""))
    }

    @Test
    fun `前面有声明、注释、DOCTYPE，标签带前缀，都找得到根`() {
        val head = "<?xml version=\"1.0\"?>\n<!-- <svg width=\"1\"> -->\n<!DOCTYPE svg [ <!ENTITY a \"<b>\"> ]>\n"
        assertEquals(SvgSize(50.0, 60.0), read("$head<svg:svg width=\"50\" height=\"60\"></svg:svg>")?.size)
    }

    // MARK: 算不算能看的图

    @Test
    fun `任一边小于 48 是徽章或图标`() {
        assertFalse("徽章", isPicture("width=\"120\" height=\"20\""))
        assertFalse("徽章，高 35", isPicture("width=\"200\" height=\"35\""))
        assertFalse("图标，只写 viewBox", isPicture("viewBox=\"0 0 24 24\""))
        assertTrue(isPicture("viewBox=\"0 0 48 48\""))
        assertTrue("都没写的算能看", isPicture(""))
    }

    @Test
    fun `正文写明了更大的显示宽高：按放大以后看`() {
        assertTrue(isPicture("viewBox=\"0 0 24 24\"", ShownSize(width = 200.0)))
        assertTrue("只写了高也一样", isPicture("viewBox=\"0 0 24 24\"", ShownSize(height = 120.0)))
        assertFalse("徽章放大到 200 宽，高还是只有 40", isPicture("width=\"100\" height=\"20\"", ShownSize(width = 200.0)))
        assertTrue("写得比自己小，不缩", isPicture("width=\"800\" height=\"100\"", ShownSize(width = 64.0)))
    }

    // MARK: 画布

    @Test
    fun `没有 viewBox 的补一个，不然放大时只画在左上角`() {
        fun drawn(svg: String) = read(svg)!!.bytes.decodeToString()
        assertEquals("<svg viewBox=\"0 0 80.0 60.0\" width=\"80\" height=\"60\">图</svg>", drawn("<svg width=\"80\" height=\"60\">图</svg>"))
        assertEquals("都没写按浏览器的 300 × 150", "<svg viewBox=\"0 0 300.0 150.0\"></svg>", drawn("<svg></svg>"))
        assertEquals("有就不动", "<svg viewBox=\"0 0 8 6\"/>", drawn("<svg viewBox=\"0 0 8 6\"/>"))
    }

    @Test
    fun `大图按长边 4096 画，不是画小了再拉大`() {
        fun large(width: Double, height: Double) = drawSize(width, height, 4096.0, 4096.0, fill = false, maxEdge = 4096)
        assertEquals(4096 to 2048, large(200.0, 100.0))
        assertEquals("自己写得更大的缩到 4096", 2048 to 4096, large(10_000.0, 20_000.0))
    }

    @Test
    fun `小格子铺满；又细又长的不会要一张几百 MB 的图`() {
        assertEquals(352 to 176, drawSize(200.0, 100.0, 300.0, 176.0, fill = true, maxEdge = 4096))
        assertEquals(1 to 4096, drawSize(48.0, 1_000_000.0, 300.0, 500.0, fill = true, maxEdge = 4096))
    }

    // MARK: 不画的

    @Test
    fun `不是 SVG、没收尾的不画`() {
        assertNull("网页里带着 svg", read("<html><svg width=\"100\" height=\"100\"></svg></html>"))
        assertNull("断在半路", read("<svg width=\"100\" height=\"100\"><path d=\"M0 0"))
        assertNull(read(""))
    }

    @Test
    fun `套得太深的不画`() {
        fun nested(depth: Int) = "<svg viewBox=\"0 0 100 100\">" + "<g>".repeat(depth) + "</g>".repeat(depth) + "</svg>"
        assertEquals(SvgSize(100.0, 100.0), read(nested(50))?.size)
        assertNull(read(nested(100_000)))
    }

    /** 每层引用上一层 [times] 次，画出来是 times 的 levels 次方个 */
    private fun doubling(levels: Int, times: Int, reference: (Int) -> String) = buildString {
        append("<svg viewBox=\"0 0 100 100\"><g id=\"l0\"><rect width=\"1\" height=\"1\"/></g>")
        for (level in 1..levels) append("<g id=\"l$level\">").append(reference(level - 1).repeat(times)).append("</g>")
        append("</svg>")
    }

    @Test
    fun `层层引用、越滚越多的不画`() {
        val use = { level: Int -> "<use xlink:href=\"#l$level\"/>" }
        assertEquals("正常的引用照画", SvgSize(100.0, 100.0), read(doubling(3, 10, use))?.size)
        assertNull("一千万个", read(doubling(7, 10, use)))
        assertNull("藏在 fill、mask 里的", read(doubling(7, 10) { "<rect mask=\"url(#l$it)\"/>" }))
    }

    @Test
    fun `自己引用自己的不画`() {
        assertNull(read("<svg viewBox=\"0 0 100 100\"><g id=\"a\"><use href=\"#a\"/></g></svg>"))
        assertEquals("链接指回自己不算", SvgSize(100.0, 100.0), read("<svg viewBox=\"0 0 100 100\"><g id=\"a\"><a href=\"#a\"/></g></svg>")?.size)
    }

    @Test
    fun `写在 style 里的引用也算，蒙版每用一次画两遍`() {
        fun styled(levels: Int, times: Int) = buildString {
            append("<svg viewBox=\"0 0 100 100\"><style>")
            for (level in 1..levels) append(".m$level { mask: url(#l${level - 1}) }\n")
            append("</style><g id=\"l0\"><rect width=\"1\" height=\"1\"/></g>")
            for (level in 1..levels) append("<mask id=\"l$level\">").append("<rect class=\"m$level\"/>".repeat(times)).append("</mask>")
            append("</svg>")
        }
        assertEquals(SvgSize(100.0, 100.0), read(styled(3, 10))?.size)
        assertNull(read(styled(9, 10)))
        assertNull("每层只用一次，套 20 层也有上百万个", read(styled(20, 1)))
    }

    // MARK: 图层

    private fun maxEdgeOf(inside: String) = read("<svg viewBox=\"0 0 100 100\">$inside</svg>")?.maxEdge

    private fun nested(times: Int, open: String) = open.repeat(times) + "<rect/>" + "</g>".repeat(times)

    @Test
    fun `半透明一层套一层：层数越多画得越小，太多就不画`() {
        val open = "<g opacity=\"0.9\">"
        assertEquals("平常的几层不缩", 4096, maxEdgeOf(nested(3, open)))
        assertEquals("画布加 15 层图层，一共还是 256MB", 2048, maxEdgeOf(nested(15, open)))
        assertEquals(1024, maxEdgeOf(nested(63, open)))
        assertNull(maxEdgeOf(nested(64, open)))
        assertEquals("并排的不同时占内存", 4096, maxEdgeOf(nested(1, open).repeat(500)))
        assertEquals("不透明的不开图层", 4096, maxEdgeOf(nested(64, "<g opacity=\"1\" fill-opacity=\"0.5\">")))
    }

    @Test
    fun `又扁又长的画布小，多几层也不用缩`() {
        val inside = nested(15, "<g opacity=\"0.9\">")
        assertEquals(4096, read("<svg viewBox=\"0 0 400 100\">$inside</svg>")?.maxEdge)
    }

    @Test
    fun `半透明写在 style 属性、style 标签里都算`() {
        fun styled(css: String, open: String) = maxEdgeOf("<style>$css</style>" + nested(15, open))
        assertEquals(2048, maxEdgeOf(nested(15, "<g style=\"fill:red; opacity:.9\">")))
        assertEquals("字符写成编号", 2048, maxEdgeOf(nested(15, "<g opacity=\"&#46;9\">")))
        assertEquals(2048, styled(".x, .a { fill: red; opacity: .9 }", "<g class=\"b a\">"))
        assertEquals(2048, styled("<![CDATA[ /* 注 } */ @media all { svg > g.a:not(.c) { opacity: 0.9 } } ]]>", "<g class=\"a\">"))
        assertEquals("* 连根和 rect 一起算，17 层", 1930, styled("* { opacity: 0.9 }", "<g>"))
        assertEquals("对不上的规则不算", 4096, styled(".c { opacity: .9 } rect.a { opacity: .9 } .a { fill-opacity: .9 }", "<g class=\"a\">"))
    }

    @Test
    fun `蒙版：自己一张，画完再叠两张，加上蒙版里面的`() {
        fun masked(times: Int, inside: String) = maxEdgeOf("<mask id=\"m\">$inside</mask>" + nested(times, "<g mask=\"url(#m)\">"))
        assertEquals("最常见的一层蒙版不缩", 4096, masked(1, "<rect/>"))
        assertEquals("1 + 2 + 蒙版里面 12", 2048, masked(1, nested(12, "<g opacity=\"0.5\">")))
    }

    // MARK: DOCTYPE 里的实体

    @Test
    fun `老版 Illustrator 的命名空间：短实体换成它的值`() {
        val svg = "<!DOCTYPE svg PUBLIC \"-//W3C//DTD SVG 1.1//EN\" \"a.dtd\" [\n\t<!ENTITY ns_svg \"http://www.w3.org/2000/svg\">\n" +
            "\t<!ENTITY ns_xlink 'http://www.w3.org/1999/xlink'>\n]>\n"
        val root = { svgNs: String, xlink: String -> "<svg xmlns=\"$svgNs\" xmlns:xlink=\"$xlink\" viewBox=\"0 0 8 6\"><text>图 &amp; &other;</text></svg>" }
        assertEquals(
            svg + root("http://www.w3.org/2000/svg", "http://www.w3.org/1999/xlink"),
            read(svg + root("&ns_svg;", "&ns_xlink;"))!!.bytes.decodeToString(),
        )
    }

    @Test
    fun `实体只换一层，换完太大的不画`() {
        val nested = "<!DOCTYPE svg [<!ENTITY a \"aaaa\"><!ENTITY b \"&a;&a;\">]><svg viewBox=\"0 0 8 6\"><text>&a;&b;</text></svg>"
        assertTrue(read(nested)!!.bytes.decodeToString().endsWith("<text>aaaa&b;</text></svg>"))
        val long = "<!DOCTYPE svg [<!ENTITY a \"${"a".repeat(200)}\">]><svg viewBox=\"0 0 8 6\"><text>${"&a;".repeat(100_000)}</text></svg>"
        assertNull("30 万字节换成 2000 万", read(long))
    }

    /** 嵌着截图的 SVG 很常见，一个属性就有几 MB */
    @Test(timeout = 10_000)
    fun `几 MB 的属性读得完，嵌着的位图交出来`() {
        val picture = "data:image/png;base64," + "A".repeat(4_000_000)
        val svg = read("<svg viewBox=\"0 0 100 100\"><image href=\"$picture\"/><image href=\"https://example.com/a.png\"/></svg>")
        assertEquals(listOf(picture.length), svg?.embedded?.map { it.length })
    }
}
