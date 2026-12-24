package dev.curator.reader.ui.gallery

import androidx.compose.ui.unit.dp
import dev.curator.reader.ui.detail.BodyImage
import dev.curator.reader.ui.detail.BodySegment
import dev.curator.reader.ui.detail.parseBody
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

private const val A = "https://example.com/a.png"
private const val B = "https://example.com/b.png"
private const val C = "https://example.com/c.png"

/** 详情里有哪些图、排第几、画多大（2026-12-24 图条） */
class GalleryTest {

    private fun urlsOf(cover: String?, vararg body: String) = galleryOf(cover, body.map { BodyImage(it) }, isDark = false).map { it.url }

    // MARK: 哪些图

    @Test
    fun `封面在前，正文图按出现顺序`() {
        assertEquals(listOf(C, A, B), urlsOf(C, A, B))
        assertEquals("没有封面就只有正文图", listOf(A, B), urlsOf(null, A, B))
        assertEquals("空白封面当没有", listOf(A), urlsOf(" ", A))
        assertEquals("只有封面", listOf(C), urlsOf(C))
        assertEquals(emptyList<String>(), urlsOf(null))
    }

    @Test
    fun `同一地址只出现一次`() {
        assertEquals(listOf(B, A), urlsOf(B, A, B, A))
        assertEquals("写法不同、归一后是同一地址", listOf(A), urlsOf("HTTPS://EXAMPLE.com/a.png", A))
    }

    @Test
    fun `封面也在正文里：用正文的图注和链接`() {
        val inBody = BodyImage(A, caption = "主界面", link = "https://example.com/demo")
        assertEquals(listOf(inBody, BodyImage(B)), galleryOf(A, listOf(BodyImage(B), inBody), isDark = false))
    }

    @Test
    fun `封面是头像：正文里的头像不进，封面照旧`() {
        val avatar = "https://avatars.githubusercontent.com/u/1?v=4"
        val body = parseBody("![某人]($avatar)\n\n![]($A)", null).images
        assertEquals(listOf(BodyImage(avatar), BodyImage(A)), galleryOf(avatar, body, isDark = false))
    }

    @Test
    fun `深浅两张各用各的地址`() {
        val pair = BodyImage(A, darkUrl = B)
        assertEquals(B, pair.address(isDark = true))
        assertEquals(A, pair.address(isDark = false))
        assertEquals("没给深色的两边一样", A, BodyImage(A).address(isDark = true))
    }

    @Test
    fun `封面正好是深色地址：深色主题只出一次，用正文的图注；浅色主题是两张`() {
        val pair = BodyImage(A, darkUrl = B, caption = "主界面")
        val body = listOf(BodyImage(C), pair)

        assertEquals(listOf(pair, BodyImage(C)), galleryOf(B, body, isDark = true))
        assertEquals(listOf(BodyImage(B), BodyImage(C), pair), galleryOf(B, body, isDark = false))
    }

    @Test
    fun `封面是浅色地址：两种主题都只出一次，排在最前`() {
        val pair = BodyImage(A, darkUrl = B)
        val body = listOf(BodyImage(C), pair)

        assertEquals(listOf(pair, BodyImage(C)), galleryOf(A, body, isDark = true))
        assertEquals(listOf(pair, BodyImage(C)), galleryOf(A, body, isDark = false))
    }

    @Test
    fun `没有图注写第几张，和页码一样从 1 数`() {
        assertEquals("第 3 张图", captionOf(BodyImage(A), 2))
        assertEquals("主界面", captionOf(BodyImage(A, caption = "主界面"), 2))
    }

    // MARK: 正文里的小图行

    @Test
    fun `正文每处图指向图条里的那一张，文字段原样留着`() {
        val content = parseBody("甲\n\n![]($A)\n\n乙\n\n![]($B)\n\n丙\n\n![]($A)", null)
        val pictures = galleryOf(C, content.images, isDark = false)

        val rows = content.segments.map { if (it is BodySegment.Image) content.placeOf(it, pictures, isDark = false) else "文" }

        assertEquals("封面占了第 0 张", listOf("文", 1, "文", 2, "文", 1), rows)
    }

    @Test
    fun `先有深浅两张、后有单独的深色那张：深色主题并成一张，两处都指向它`() {
        val pair = "<picture><source media=\"(prefers-color-scheme: dark)\" srcset=\"$B\"><img src=\"$A\"></picture>"
        val content = parseBody("$pair\n\n甲\n\n![]($B)\n\n乙\n\n![]($C)", null)

        fun shown(isDark: Boolean): Pair<List<String>, List<Any?>> {
            val pictures = galleryOf(null, content.images, isDark)
            val rows = content.segments.map {
                if (it is BodySegment.Image) content.placeOf(it, pictures, isDark) else "文"
            }
            return pictures.map { it.address(isDark) } to rows
        }

        assertEquals(listOf(B, C) to listOf(0, "文", 0, "文", 1), shown(isDark = true))
        assertEquals("浅色主题照旧是三张", listOf(A, B, C) to listOf(0, "文", 1, "文", 2), shown(isDark = false))
    }

    @Test
    fun `去掉徽章后：它那一行不出，后面的往前数`() {
        val content = parseBody("![]($A)\n\n甲\n\n![]($B)", null)
        val kept = content.images.filterNot { it.url == A }

        val rows = content.segments.map { if (it is BodySegment.Image) content.placeOf(it, kept, isDark = false) else "文" }

        assertEquals(listOf(null, "文", 0), rows)
    }

    // MARK: 去掉几张之后停在哪

    @Test
    fun `前面的图去掉，看着的还是那张`() {
        val all = listOf(A, B, C).map { BodyImage(it) }
        assertEquals(1, indexAfterDrop(C, all, all.drop(1)))
    }

    @Test
    fun `看着的那张自己去掉了：停在后面一张，后面没有就停在最后`() {
        val all = listOf(A, B, C).map { BodyImage(it) }
        assertEquals("去掉中间的 B，停在 C", 1, indexAfterDrop(B, all, listOf(all[0], all[2])))
        assertEquals("去掉末尾的 C，停在 B", 1, indexAfterDrop(C, all, all.take(2)))
        assertEquals("一张不剩", -1, indexAfterDrop(A, all.take(1), emptyList()))
    }

    // MARK: 尺寸

    @Test
    fun `图条高度：竖图过半才加高`() {
        assertEquals(268.dp, stripHeight(listOf(0.46f, 0.46f, 1.6f)))
        assertEquals("正好一半不算过半", 176.dp, stripHeight(listOf(0.46f, 1.6f)))
        assertEquals("0.7 不算竖图", 176.dp, stripHeight(listOf(0.7f, 0.7f)))
        assertEquals("还不知道比例的不算竖图", 176.dp, stripHeight(listOf(0.46f, null, null)))
    }

    @Test
    fun `图条宽度：按比例，夹在 96 到 336 之间`() {
        assertEquals(264f, stripWidth(1.5f, 176.dp).value, 0.1f)
        assertEquals(134f, stripWidth(0.5f, 268.dp).value, 0.1f)
        assertEquals("很窄的长图", 96f, stripWidth(0.2f, 268.dp).value, 0.1f)
        assertEquals("很宽的横幅", 336f, stripWidth(4f, 176.dp).value, 0.1f)
        assertEquals("不知道比例按 16:9", 312.9f, stripWidth(null, 176.dp).value, 0.1f)
    }

    @Test
    fun `只有一张：占满一行，太高就按高度收窄`() {
        val wide = singleSize(2f, maxWidth = 400.dp, maxHeight = 280.dp)
        assertEquals(400f, wide.width.value, 0.1f)
        assertEquals(200f, wide.height.value, 0.1f)

        val tall = singleSize(0.5f, maxWidth = 400.dp, maxHeight = 280.dp)
        assertEquals(140f, tall.width.value, 0.1f)
        assertEquals(280f, tall.height.value, 0.1f)

        assertEquals("不知道比例按 16:9", 225f, singleSize(null, 400.dp, 280.dp).height.value, 0.1f)
    }

    // MARK: 收回时滚到哪

    @Test
    fun `图条全在屏上就不滚，滚出去了就滚回来`() {
        assertEquals(500, scrollToShow(top = 50, height = 200, scroll = 500, viewport = 1000, margin = 100))
        assertEquals("在上面", 100, scrollToShow(top = -300, height = 200, scroll = 500, viewport = 1000, margin = 100))
        assertEquals("在下面", 1300, scrollToShow(top = 900, height = 200, scroll = 500, viewport = 1000, margin = 100))
        assertEquals("不会滚过头", 0, scrollToShow(top = -480, height = 200, scroll = 500, viewport = 1000, margin = 100))
    }

    @Test
    fun `横向列表里停在正中`() {
        // 屏宽 1000、这一项宽 200：左边该空出 400，其中 50 是列表自己的留白
        assertEquals(-350, centeringOffset(viewport = 1000, item = 200, padding = 50))
    }

    @Test
    fun `没有图的正文什么都不出`() {
        val content = parseBody("只有文字", null)
        assertEquals(emptyList<BodyImage>(), galleryOf(null, content.images, isDark = false))
        assertNull(content.segments.filterIsInstance<BodySegment.Image>().firstOrNull())
    }
}
