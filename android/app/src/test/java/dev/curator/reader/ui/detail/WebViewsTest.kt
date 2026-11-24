package dev.curator.reader.ui.detail

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** B 站链接判定与 bvid 提取（对齐 Mac 端播放支持三态：BV 直链可播 / av·b23 退化外链）。 */
class WebViewsTest {
    @Test
    fun `bilibili hosts cover main site subdomains and b23 short links`() {
        assertTrue(isBilibiliLink("https://www.bilibili.com/video/BV1xx411c7mD"))
        assertTrue(isBilibiliLink("https://m.bilibili.com/video/av170001"))
        assertTrue("b23 短链——旧判定 contains(bilibili.com) 漏掉", isBilibiliLink("https://b23.tv/AcrKTPv"))
        assertFalse("路径里出现域名不算", isBilibiliLink("https://example.com/bilibili.com"))
        assertFalse("前缀拼不算子域", isBilibiliLink("https://notbilibili.com.evil.dev/"))
        assertFalse(isBilibiliLink(null))
    }

    @Test
    fun `bvid is extracted only from bilibili links carrying a BV id`() {
        assertEquals("BV1xx411c7mD", bvidOf("https://www.bilibili.com/video/BV1xx411c7mD/?p=1"))
        assertNull("b23 短链不含 BV 号——需重定向解析，退化外链", bvidOf("https://b23.tv/AcrKTPv"))
        assertNull("av 形态不内嵌", bvidOf("https://www.bilibili.com/video/av170001"))
        assertNull(bvidOf(null))
    }

    @Test
    fun `source host is the lowercased site of the link`() {
        assertEquals("www.bilibili.com", sourceHost("https://www.bilibili.com/video/BV1rAxi6TEVM"))
        assertEquals("b23.tv", sourceHost("https://b23.tv/AcrKTPv"))
        assertEquals("scheme/host 大小写归一", "example.com", sourceHost("HTTPS://Example.COM/a/b?q=1"))
        assertNull("解析不出 host，交给调用方回退文案", sourceHost("not a url"))
        assertNull(sourceHost(null))
    }

    @Test
    fun `external open uses the bilibili app deep link only for embeddable videos`() {
        assertEquals(
            "bilibili://video/BV1rAxi6TEVM",
            externalOpenUri("https://www.bilibili.com/video/BV1rAxi6TEVM/?p=1"),
        )
        assertEquals("非 B 站链接原样", "https://example.com/a", externalOpenUri("https://example.com/a"))
        assertEquals(
            "av/b23 无 bvid——走原地址，由系统选择框打开",
            "https://b23.tv/AcrKTPv",
            externalOpenUri("https://b23.tv/AcrKTPv"),
        )
    }
}
