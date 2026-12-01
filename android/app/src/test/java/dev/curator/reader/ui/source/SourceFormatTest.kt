package dev.curator.reader.ui.source

import dev.curator.reader.data.SourceItemDto
import dev.curator.reader.ui.detail.isWebLink
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** 来源页的展示格式化（修订 14）：时长签与库里条目同式、脚注口径、胶囊分段段标题截断、来源行判定。 */
class SourceFormatTest {
    @Test
    fun `duration tag matches the library format and hides non-positive values`() {
        assertEquals("10:30", formatSourceDuration(630))
        assertEquals("00:09", formatSourceDuration(9))
        assertEquals("1:02:05", formatSourceDuration(3725))
        assertNull("缺省不出", formatSourceDuration(null))
        assertNull("0 不出（Mac 端 durationLabel 口径）", formatSourceDuration(0))
        assertNull("负数不出", formatSourceDuration(-5))
    }

    @Test
    fun `footnote is the uploader for videos and the folder or host for links`() {
        assertEquals("UP 主：某 UP 主", sourceFootnoteOf(video(author = "某 UP 主")))
        assertNull("视频没有 UP 主就不出脚注", sourceFootnoteOf(video(author = null)))
        assertEquals("所在子文件夹优先", "前端 / 教程", sourceFootnoteOf(link(origin = "前端 / 教程")))
        assertEquals("没有子文件夹退域名", "example.com", sourceFootnoteOf(link(origin = null)))
    }

    @Test
    fun `shelf label is kept when it fits and cut with an ellipsis otherwise`() {
        assertEquals("稍后再看", fitShelfLabel("稍后再看", maxEm = 5f))
        assertEquals("默认收…", fitShelfLabel("默认收藏夹", maxEm = 4f))
        assertTrue("截断后必然放得下", emWidthOf(fitShelfLabel("默认收藏夹", maxEm = 4f)) <= 4f)
    }

    @Test
    fun `only http and https links get the source row`() {
        assertTrue(isWebLink("https://www.bilibili.com/video/BV1xx411c7mD"))
        assertTrue(isWebLink("http://example.com"))
        assertFalse("浏览器内部页跳不出去，不出来源行", isWebLink("dia://space/1"))
        assertFalse(isWebLink(""))
        assertFalse(isWebLink(null))
    }

    private fun video(author: String?) = SourceItemDto(
        id = "bilibili:BV1xx411c7mD",
        title = "夹内视频",
        url = "https://www.bilibili.com/video/BV1xx411c7mD",
        isVideo = true,
        author = author,
        sourceTag = "稍后再看",
    )

    private fun link(origin: String?) = SourceItemDto(
        id = "bookmark:1",
        title = "一个网址",
        url = "https://example.com/a",
        sourceTag = "书签/前端",
        origin = origin,
    )
}
