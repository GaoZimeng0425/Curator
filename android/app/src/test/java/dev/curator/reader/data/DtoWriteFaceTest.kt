package dev.curator.reader.data

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * 写面 DTO fixture 契约（FR1.3/FR2.2 · 261122-android-share-capture）：与服务端
 * 响应形状逐字段钉漂移——capture 响应=回环 /capture 冻结形状（CaptureRequestPipeline
 * 唯一形状），move 响应=RemoteReadModels.MoveResult；MoveRequest 序列化字段名
 * 与服务端解码逐字对齐。fixture 一旦漂移（服务端改形状）此测试先红。
 */
class DtoWriteFaceTest {
    private val json = Json { ignoreUnknownKeys = true }

    private fun fixture(name: String): String =
        javaClass.classLoader!!.getResourceAsStream(name)!!
            .readBytes().decodeToString()

    @Test
    fun `parses capture outcome fixture with loopback item shape`() {
        val decoded = json.decodeFromString<CaptureOutcome>(fixture("capture-outcome.json"))
        assertEquals("created", decoded.outcome)
        assertFalse(decoded.isExisting)
        assertEquals("example.com/write-face", decoded.item.canonicalKey)
        assertEquals("article", decoded.item.type)
        assertEquals("写面条目", decoded.item.title)
        assertEquals("https://example.com/write-face", decoded.item.url)
    }

    @Test
    fun `capture outcome tolerates existing kind and omitted url`() {
        val minimal = """
            {"outcome":"existing","item":{"canonicalKey":"example.com/x","type":"videoLink","title":"已存在"}}
        """.trimIndent()
        val decoded = json.decodeFromString<CaptureOutcome>(minimal)
        assertTrue("判重命中如实告知（FR1.5）", decoded.isExisting)
        assertEquals("url 缺省空串——与服务端 url: item.url ?? \"\" 同形", "", decoded.item.url)
    }

    @Test
    fun `parses move result fixture with relative path`() {
        val decoded = json.decodeFromString<MoveResult>(fixture("move-result.json"))
        assertTrue(decoded.moved)
        assertEquals("path 为相对资料库根的落点", "开发/工具/curator-a1b2c3d4.md", decoded.path)
    }

    @Test
    fun `move request serializes id and destDir field names`() {
        val encoded = json.encodeToString(MoveRequest.serializer(), MoveRequest(id = "a1b2c3d4", destDir = "开发/工具"))
        val fields = json.parseToJsonElement(encoded).jsonObject
        assertEquals("字段名 id 与服务端 MoveRequest 同名", "a1b2c3d4", fields["id"]!!.jsonPrimitive.content)
        assertEquals("字段名 destDir（camelCase）逐字对齐", "开发/工具", fields["destDir"]!!.jsonPrimitive.content)
    }
}
