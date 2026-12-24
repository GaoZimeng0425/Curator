package dev.curator.reader.ui.gallery

import dev.curator.reader.ui.common.ImagePhase
import dev.curator.reader.ui.detail.BodyImage
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

private const val LIGHT = "https://example.com/light.png"
private const val DARK = "https://example.com/dark.png"
private const val OTHER = "https://example.com/other.png"

/** 图加载回来才知道的事：比例、是不是徽章、重试过几次 */
class ImageLedgerTest {
    private val images = listOf(BodyImage(LIGHT, darkUrl = DARK), BodyImage(OTHER))

    @Test
    fun `加载回来发现是徽章就去掉，断网的留着等重试`() {
        val ledger = ImageLedger()
        ledger.record(OTHER, ImagePhase.Failed)
        assertEquals(images, ledger.keep(images, isDark = false))

        ledger.record(LIGHT, ImagePhase.NotPicture)
        assertEquals(listOf(BodyImage(OTHER)), ledger.keep(images, isDark = false))
    }

    @Test
    fun `深浅两张分开记：浅色那张是徽章，不影响深色主题`() {
        val ledger = ImageLedger()
        ledger.record(LIGHT, ImagePhase.NotPicture)
        assertEquals(images, ledger.keep(images, isDark = true))
    }

    @Test
    fun `比例以第一次加载到的为准`() {
        val ledger = ImageLedger()
        assertNull(ledger.ratio(LIGHT))

        ledger.record(LIGHT, ImagePhase.Loaded(1.6f))
        ledger.record(LIGHT, ImagePhase.Loaded(1.597f))

        assertEquals(1.6f, ledger.ratio(LIGHT))
        assertNull(ledger.ratio(DARK))
    }

    @Test
    fun `点重试只重新请求那一张`() {
        val ledger = ImageLedger()
        ledger.retry(LIGHT)
        ledger.retry(LIGHT)
        assertEquals(2, ledger.attempt(LIGHT))
        assertEquals(0, ledger.attempt(OTHER))
    }
}
