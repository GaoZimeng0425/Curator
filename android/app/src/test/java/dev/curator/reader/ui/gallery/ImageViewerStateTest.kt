package dev.curator.reader.ui.gallery

import androidx.compose.ui.geometry.Rect
import dev.curator.reader.ui.common.ImagePhase
import dev.curator.reader.ui.detail.BodyImage
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** 大图页开着哪几张、停在哪张 */
class ImageViewerStateTest {
    private val ledger = ImageLedger()
    private val viewer = ImageViewerState(ledger)
    private val images = (0..4).map { BodyImage("https://example.com/$it.png") }
    private val spot = ImageSpot(Rect(0f, 0f, 100f, 100f), corner = 12f)

    private fun open(index: Int) = viewer.open(images, images[index].url, spot)

    private fun page() = viewer.page(isDark = false)

    private fun goTo(page: Int) = viewer.goTo(page, isDark = false)

    @Test
    fun `打开就停在点的那张`() {
        assertFalse(viewer.isOpen)
        open(3)
        assertTrue(viewer.isOpen)
        assertEquals(3, page())
        assertEquals(spot, viewer.origin)
    }

    @Test
    fun `点缩略图翻到那张，到头不越界`() {
        open(2)
        assertEquals(4, goTo(4))
        assertEquals(4, page())
        assertEquals("过了最后一张停在最后一张", 4, goTo(5))
        assertEquals("过了第一张停在第一张", 0, goTo(-1))
        assertEquals(0, page())
    }

    @Test
    fun `滑动翻页跟着停的那张走`() {
        open(0)
        viewer.show(images[1].url)
        assertEquals(1, page())
    }

    @Test
    fun `前面有图当徽章去掉：还停在同一张，页码往前数`() {
        open(3)
        ledger.record(images[0].url, ImagePhase.NotPicture)

        assertEquals(2, page())
        assertEquals(images[3].url, viewer.currentKey)
        assertEquals(images.drop(1), viewer.images(isDark = false))
    }

    @Test
    fun `看着的那张自己是徽章：换到后面一张`() {
        open(1)
        ledger.record(images[1].url, ImagePhase.NotPicture)

        assertEquals(images[2], viewer.images(isDark = false)[page()])
        assertEquals("接着翻也对得上", 2, goTo(page() + 1))
        assertEquals(images[3].url, viewer.currentKey)
    }

    @Test
    fun `全是徽章：一张不剩，翻页不出错`() {
        open(0)
        images.forEach { ledger.record(it.url, ImagePhase.NotPicture) }
        assertEquals(emptyList<BodyImage>(), viewer.images(isDark = false))
        assertEquals(-1, goTo(1))
    }

    @Test
    fun `切深浅色停在同一张`() {
        val pair = BodyImage("https://example.com/light.png", darkUrl = "https://example.com/dark.png")
        viewer.open(images + pair, pair.url, spot)
        assertEquals(5, viewer.page(isDark = false))
        assertEquals(5, viewer.page(isDark = true))
    }

    @Test
    fun `开着时切到深色，两张变成同一张：并成一张，停在它上面`() {
        val pair = BodyImage("https://example.com/light.png", darkUrl = "https://example.com/dark.png")
        val alone = BodyImage("https://example.com/dark.png")
        viewer.open(listOf(pair, images[0], alone, images[1]), alone.url, spot)

        assertEquals(2, viewer.page(isDark = false))
        assertEquals(listOf(pair, images[0], images[1]), viewer.images(isDark = true))
        assertEquals(0, viewer.page(isDark = true))
    }

    @Test
    fun `返回先放收回的动画，放完才算关上；收回途中不再翻页`() {
        open(2)
        viewer.close()
        assertTrue(viewer.isOpen)
        assertTrue(viewer.isClosing)

        viewer.show(images[4].url)
        assertEquals("还落回原来那张", images[2].url, viewer.currentKey)

        viewer.finish()
        assertFalse(viewer.isOpen)
        assertNull(viewer.origin)
    }

    @Test
    fun `关上再打开从头来，开着时再点不重开`() {
        open(2)
        viewer.settle()
        open(4)
        assertEquals("开着时点别的不理", 2, page())

        viewer.close()
        viewer.finish()
        open(4)
        assertEquals(4, page())
        assertFalse("重新放入场", viewer.isSettled)
        assertFalse(viewer.isClosing)
    }

    @Test
    fun `点的图不在里面就不打开`() {
        viewer.open(images, "https://example.com/none.png", spot)
        assertFalse(viewer.isOpen)
    }
}
