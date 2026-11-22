package dev.curator.reader

import dev.curator.reader.data.ItemDetail
import dev.curator.reader.data.ItemsResponse
import dev.curator.reader.data.SearchResponse
import dev.curator.reader.data.TreeResponse
import kotlinx.serialization.json.Json
import org.junit.Assert.assertEquals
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
