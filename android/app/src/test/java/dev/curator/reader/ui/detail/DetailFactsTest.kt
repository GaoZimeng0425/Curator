package dev.curator.reader.ui.detail

import dev.curator.reader.data.ConnectionPayload
import dev.curator.reader.data.ItemDetail
import dev.curator.reader.data.SourceItemDto
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * 库详情与来源详情是同一段代码（2026-12-01）：两边只在映射上不同，画法同一个 [DetailBody]。
 * 这里钉住映射与两处此前各写各的、已经不一样的规则（UP 主行、时长签）。
 */
class DetailFactsTest {
    private val connection = ConnectionPayload(v = 1, host = "100.64.0.1", port = 8765, token = "t")

    @Test fun `库条目：本地图片优先、日期在 meta 行右端`() {
        val facts = detailFactsOf(
            ItemDetail(id = "a1b2c3d4", title = "标题", url = "https://example.com", type = "article",
                created = 0, cover = "https://example.com/c.png", hasImage = true, tags = listOf("AI")),
            connection,
        )

        assertEquals("http://100.64.0.1:8765/api/v1/images/a1b2c3d4?kind=cover", facts.coverModel)
        assertEquals("文章", facts.typeTitle)
        assertEquals(listOf("AI"), facts.tags)
        assertEquals(10, facts.metaTrailing.length)
    }

    @Test fun `来源条目：远程封面、来源标签在 meta 行右端、没有标签与正文`() {
        val facts = detailFactsOf(
            SourceItemDto(id = "s1", title = "视频", url = "https://www.bilibili.com/video/BV1xx411c7mD",
                isVideo = true, summary = "简介", cover = "https://i0.hdslb.com/c.jpg", author = "某 UP 主",
                duration = 630, sourceTag = "B站收藏夹/前端教程"),
        )

        assertEquals("https://i0.hdslb.com/c.jpg", facts.coverModel)
        assertEquals("视频", facts.typeTitle)
        assertEquals("B站收藏夹/前端教程", facts.metaTrailing)
        assertEquals("简介", facts.description)
        assertEquals(emptyList<String>(), facts.tags)
        assertEquals("", facts.body)
    }

    @Test fun `UP 主行两边同一条规则：只有视频且不空白才出`() {
        val video = detailFactsOf(
            SourceItemDto(id = "s1", title = "t", url = "https://b23.tv/x", isVideo = true, author = "  ", sourceTag = "x"),
        )
        val libraryVideo = detailFactsOf(
            ItemDetail(id = "a", title = "t", type = "videoLink", created = 0, author = ""),
            null,
        )
        val libraryArticle = detailFactsOf(
            ItemDetail(id = "a", title = "t", type = "article", created = 0, author = "作者"),
            null,
        )

        assertNull("空白 UP 主不出（此前库详情会出一个空的「UP 主：」）", uploaderLineOf(video))
        assertNull(uploaderLineOf(libraryVideo))
        assertNull("不是视频不出", uploaderLineOf(libraryArticle))
        assertEquals("UP 主：某人", uploaderLineOf(video.copy(author = "某人")))
    }

    @Test fun `时长签两边同一条规则：0 与缺省不出`() {
        assertNull(formatDurationLabel(0))
        assertNull(formatDurationLabel(null))
        assertEquals("10:30", formatDurationLabel(630))
        assertEquals("1:02:05", formatDurationLabel(3725))
    }
}
