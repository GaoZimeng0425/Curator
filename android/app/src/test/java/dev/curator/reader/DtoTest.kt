package dev.curator.reader

import dev.curator.reader.data.ItemDetail
import dev.curator.reader.data.ItemsResponse
import dev.curator.reader.data.PageMeta
import dev.curator.reader.data.SearchResponse
import dev.curator.reader.data.SidebarResponse
import dev.curator.reader.data.SourceItemDto
import dev.curator.reader.data.SourceItemsResponse
import dev.curator.reader.data.SourcesResponse
import dev.curator.reader.data.TagCount
import dev.curator.reader.data.TreeResponse
import kotlinx.serialization.json.Json
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * DTO fixture 解析契约（FR2.1）：JSON 形状与服务端 RemoteReadModels 逐字段对齐——
 * fixture 一旦漂移（服务端改形状）此测试先红。
 */
class DtoTest {
    private val json = Json { ignoreUnknownKeys = true }

    private fun fixture(name: String): String =
        javaClass.classLoader!!.getResourceAsStream(name)!!
            .readBytes().decodeToString()

    @Test
    fun `parses tree fixture with nested nodes`() {
        val decoded = json.decodeFromString<TreeResponse>(fixture("tree.json"))
        assertEquals(1, decoded.nodes.size)
        val dev = decoded.nodes[0]
        assertEquals("开发", dev.name)
        assertEquals("开发", dev.path)
        assertEquals(2, dev.count)
        assertEquals(1, dev.children.size)
        assertEquals("工具", dev.children[0].name)
        assertEquals(1, dev.children[0].count)
    }

    @Test
    fun `parses sidebar fixture scopes in server order`() {
        val decoded = json.decodeFromString<SidebarResponse>(fixture("sidebar.json"))

        assertEquals(5, decoded.scopes.size)
        // 顺序即服务端给的顺序（抽屉照着画，端侧不排序）；id 取值是端侧分派的契约面
        assertEquals(listOf("all", "starred", "inbox", "source:bilibili", "source:dia"), decoded.scopes.map { it.id })
        assertEquals(listOf("全部", "星标", "待整理", "B 站", "Dia"), decoded.scopes.map { it.title })
        assertEquals(listOf(1295, 0, 46, 6, 0), decoded.scopes.map { it.count })
    }

    @Test
    fun `parses sidebar fixture directory and tag sections`() {
        val decoded = json.decodeFromString<SidebarResponse>(fixture("sidebar.json"))

        assertEquals("目录", decoded.directories.title)
        assertEquals(1, decoded.directories.items.size)
        val ai = decoded.directories.items[0]
        assertEquals("AI", ai.name)
        assertEquals("AI", ai.path)
        assertEquals(536, ai.count)
        assertTrue(ai.children.isEmpty())

        assertEquals("标签", decoded.tags.title)
        assertEquals(listOf(TagCount("稍后再看", 1)), decoded.tags.items)
    }

    // —— 来源目录（修订 14：Mac 上「同步」保存下来的列表，只读）——

    @Test
    fun `parses sources fixture in server order with shelves`() {
        val decoded = json.decodeFromString<SourcesResponse>(fixture("sources.json"))

        // 顺序即服务端给的顺序（bilibili、dia），端侧照着画、不排序
        assertEquals(listOf("bilibili", "dia"), decoded.sources.map { it.id })
        assertEquals(listOf("B 站", "Dia"), decoded.sources.map { it.title })
        assertTrue("同步过才有清单", decoded.sources[0].synced)
        assertFalse("没同步过", decoded.sources[1].synced)

        val shelves = decoded.sources[0].shelves
        assertEquals(listOf("bilibili:folder:791", "bilibili:watchlater"), shelves.map { it.id })
        assertEquals(listOf("默认收藏夹", "稍后再看"), shelves.map { it.title })
        assertEquals(listOf(791, 12), shelves.map { it.count })
        assertTrue("没同步过 shelves 是空数组", decoded.sources[1].shelves.isEmpty())
        // 旧服务端不给登录 / 失败两个字段：取默认值，不崩
        assertEquals(listOf(false, false), decoded.sources.map { it.loginRequired })
        assertEquals(listOf<String?>(null, null), decoded.sources.map { it.syncFailure })
    }

    @Test
    fun `parses a wiki page with rendered markdown and refs`() {
        val page = json.decodeFromString<dev.curator.reader.data.WikiPageDto>(fixture("wiki-page.json"))

        assertEquals("agent-记忆库", page.slug)
        assertTrue("条目引用已是 curator-item 链接", page.markdown.contains("curator-item://e273e10f"))
        assertEquals(listOf(true, false), page.refs.map { it.inLibrary })
        assertNull("不在库的没有标题", page.refs[1].title)
    }

    @Test
    fun `parses login required and sync failure like the mac shows`() {
        val decoded = json.decodeFromString<SourcesResponse>(fixture("sources-login.json"))

        assertTrue("B 站登录过期", decoded.sources[0].loginRequired)
        assertTrue("登录过期不列清单", decoded.sources[0].shelves.isEmpty())
        assertEquals("B 站未登录或登录已过期", decoded.sources[0].syncFailure)
        assertFalse(decoded.sources[1].loginRequired)
        assertNull("没给 = 没失败", decoded.sources[1].syncFailure)
    }

    @Test
    fun `parses source items fixture with page meta`() {
        val decoded = json.decodeFromString<SourceItemsResponse>(fixture("source-items.json"))

        assertEquals(1, decoded.items.size)
        val entry = decoded.items[0]
        assertEquals("清单内稳定键，带来源前缀", "bilibili:BV1xx411c7mD", entry.id)
        assertEquals("夹内视频", entry.title)
        assertEquals("https://www.bilibili.com/video/BV1xx411c7mD", entry.url)
        assertTrue(entry.isVideo)
        assertEquals("视频简介", entry.summary)
        assertEquals("https://i0.hdslb.com/bfs/archive/BV1xx411c7mD.jpg", entry.cover)
        assertEquals("某 UP 主", entry.author)
        assertEquals(630, entry.duration)
        assertEquals("B站收藏夹/前端教程", entry.sourceTag)
        assertNull("origin 可空", entry.origin)
        assertFalse("还没收藏：不在库里", entry.inLibrary)
        assertNull(entry.libraryItemID)
        assertEquals(PageMeta(page = 1, pageSize = 50, total = 791, totalPages = 16), decoded.page)
    }

    @Test
    fun `source item tolerates omitted nullable fields and marks in-library id`() {
        val decoded = json.decodeFromString<SourceItemDto>(
            """{"id":"dia:tabs:open","title":"打开的网址","url":"https://example.com/a","sourceTag":"Dia/Profile 1"}"""
        )

        assertFalse(decoded.isVideo)
        assertNull(decoded.summary)
        assertNull(decoded.cover)
        assertNull(decoded.author)
        assertNull(decoded.duration)
        assertNull(decoded.origin)
        assertFalse(decoded.inLibrary)
        assertNull(decoded.libraryItemID)

        val inLibrary = json.decodeFromString<SourceItemDto>(
            """{"id":"bilibili:BV1rAxi6TEVM","title":"已在库的视频","url":"https://www.bilibili.com/video/BV1rAxi6TEVM",
                |"isVideo":true,"sourceTag":"稍后再看","inLibrary":true,"libraryItemID":"0a1b2c3d"}""".trimMargin()
        )
        assertTrue(inLibrary.inLibrary)
        assertEquals("已在库时带库里那条的 id（8 位小写 hex）", "0a1b2c3d", inLibrary.libraryItemID)
    }

    @Test
    fun `parses items fixture with page meta`() {
        val decoded = json.decodeFromString<ItemsResponse>(fixture("items.json"))
        assertEquals(2, decoded.items.size)
        val first = decoded.items[0]
        assertEquals("a1b2c3d4", first.id)
        assertEquals("rust 入门", first.title)
        assertEquals(listOf("rust", "入门"), first.tags)
        assertTrue(first.starred)
        assertEquals(1763800000L, first.created)
        assertTrue(first.hasImage)
        assertEquals("using", first.status)
        val page = decoded.page
        assertEquals(1, page.page)
        assertEquals(50, page.pageSize)
        assertEquals(5, page.total)
        assertEquals(3, page.totalPages)
    }

    @Test
    fun `parses detail fixture with body and note`() {
        val decoded = json.decodeFromString<ItemDetail>(fixture("detail.json"))
        assertEquals("详情样例", decoded.title)
        assertEquals("## 正文标题\n\n正文内容。", decoded.body)
        assertEquals("用户笔记", decoded.note)
        assertEquals("article", decoded.type)
        assertEquals("https://example.com/detail", decoded.url)
        assertNotNull(decoded.cover)
    }

    @Test
    fun `parses search fixture ranked by server`() {
        val decoded = json.decodeFromString<SearchResponse>(fixture("search.json"))
        assertEquals(2, decoded.items.size)
        assertEquals("排序由服务端 WikiQuery 权重决定", "rust 入门", decoded.items[0].title)
        assertEquals(2, decoded.page.total)
    }

    @Test
    fun `tolerates omitted optional fields`() {
        val minimal = """{"id":"a1b2c3d4","title":"t","type":"article","created":1}"""
        val decoded = json.decodeFromString<ItemDetail>(minimal)
        assertNull(decoded.url)
        assertEquals("", decoded.body)
        assertEquals(emptyList<String>(), decoded.tags)
    }
}
