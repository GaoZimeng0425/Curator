package dev.curator.reader.ui.common

import java.util.Base64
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

    @Test(timeout = 10_000)
    fun `标签太多的不画`() {
        fun many(count: Int) = "<svg viewBox=\"0 0 100 100\">" + "<g/>".repeat(count) + "</svg>"
        assertEquals(SvgSize(100.0, 100.0), read(many(150_000))?.size)
        assertNull(read(many(200_000)))
        assertNull("切到上限就停，后面没收尾也不去看", read(many(1_200_000) + "<"))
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
        val picture = "A".repeat(4_000_000)
        val svg = read("<svg viewBox=\"0 0 100 100\"><image href=\"data:image/png;base64,$picture\"/><image href=\"https://example.com/a.png\"/></svg>")
        assertEquals(listOf(picture.length), svg?.embeddedBase64?.map { it.length })
    }

    @Test
    fun `嵌着的位图不管写在哪个属性里、怎么写都找得到`() {
        // 解开是「位图」的文件头；后面多带几个字不要紧，但要解得开
        fun embedded(inside: String) = read("<svg viewBox=\"0 0 100 100\">$inside</svg>")!!.embeddedBase64
            .map { Base64.getDecoder().decode(it).decodeToString().take(6) }
        val png = "data:image/png;base64,aGVhZGVy"
        val found = listOf("header")
        assertEquals(found, embedded("<image xl:href='$png'/>"))
        assertEquals("字符写成编号", found, embedded("<image href=\"&#x64;at&#0000000097;:image/png;base&#54;4,aGVhZGVy\"/>"))
        assertEquals("前面有不相干的 data:", found, embedded("<text>data: a</text><image href=\"$png\"/>"))
        assertEquals("双引号里夹单引号", found, embedded("<image href=\"data:image/png';base64,aGVhZGVy\"/>"))
        assertEquals("单引号里夹双引号", found, embedded("<image href='data:image/png;base64,aGV\"hZGVy'/>"))
        assertEquals("夹着换行和写成实体的符号", found, embedded("<image href=\"data:image/png;base64,&lt;aGV\n&#60;hZ&amp;GVy\"/>"))
        assertEquals("后面还有别的属性，正好多出 1 个字也解得开", found, embedded("<image href=\"$png\" x=\"1\"/>"))
        assertEquals("自己带着 = 结尾的", listOf("head"), embedded("<image href=\"data:image/png;base64,aGVhZA==\" width=\"9\"/>"))
        assertEquals("一个标签里两处", found + found, embedded("<image href=\"$png\" xl:href=\"$png\"/>"))
    }
}
