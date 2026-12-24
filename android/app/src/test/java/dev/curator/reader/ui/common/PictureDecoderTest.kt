package dev.curator.reader.ui.common

import java.io.IOException
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** 图取回来之后再筛一次：徽章、图标、SVG 去掉，断网的才给重试 */
class PictureDecoderTest {
    @Test
    fun `任一边小于 48 像素不当图看`() {
        assertTrue(isPicture(48, 48))
        assertFalse("徽章", isPicture(120, 20))
        assertFalse("竖着的细条", isPicture(47, 900))
        assertFalse("SVG 和网页读不出尺寸", isPicture(-1, -1))
    }

    @Test
    fun `不是图的去掉，取不回来的给重试`() {
        assertEquals(ImagePhase.NotPicture, failureOf(NotPictureException(120, 20)))
        assertEquals(ImagePhase.Failed, failureOf(IOException("断网")))
    }
}
