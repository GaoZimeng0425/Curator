package dev.curator.reader.data

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.boolean
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * 分享内容映射契约（FR1.2 · 261122-android-share-capture）：载荷形状对齐服务端契约 C2——
 * 优先级 URL > 图片 > 文本、文本里的 http(s) 链接 → url、其余文本 → name、图片 → imageData；
 * suggestedType 永不预设、destDir 仅显式携带。
 * 修订 14 增补：来源条目 → 收藏载荷（mapSourceItem），同一个 C2 契约。
 */
class ShareContentMapperTest {
    private val json = Json { ignoreUnknownKeys = true }

    private fun fieldsOf(mapped: ShareContentMapper.MappedCapture) =
        json.parseToJsonElement(mapped.payloadJSON).jsonObject

    @Test
    fun `explicit url wins and never presets suggestedType`() {
        val mapped = ShareContentMapper.map(
            ShareContentMapper.SharedContent(url = " https://example.com/article ", text = "附带文本"),
        )

        val fields = fieldsOf(mapped!!)
        assertEquals("url", fields["source"]!!.jsonPrimitive.content)
        assertEquals("URL 去首尾空白", "https://example.com/article", fields["value"]!!.jsonPrimitive.content)
        assertNull("suggestedType 永不预设——类型由服务端识别", fields["suggestedType"])
        assertNull(mapped.imageData)
    }

    @Test
    fun `http text maps to url and plain text maps to name`() {
        val http = ShareContentMapper.map(
            ShareContentMapper.SharedContent(text = "https://example.com/from-text"),
        )!!
        assertEquals("url", fieldsOf(http)["source"]!!.jsonPrimitive.content)
        assertEquals("https://example.com/from-text", fieldsOf(http)["value"]!!.jsonPrimitive.content)

        val plain = ShareContentMapper.map(
            ShareContentMapper.SharedContent(text = "Kotlin Flow 协程"),
        )!!
        assertEquals("name", fieldsOf(plain)["source"]!!.jsonPrimitive.content)
        assertEquals("Kotlin Flow 协程", fieldsOf(plain)["value"]!!.jsonPrimitive.content)
        assertNull("name 载荷不带 url 键", fieldsOf(plain)["url"])
    }

    @Test
    fun `link inside title-plus-url text is extracted as url`() {
        // B 站 App 分享形态（2026-11-23 真机实锤）：标题 + 空格 + 短链一整段
        val bili = ShareContentMapper.map(
            ShareContentMapper.SharedContent(
                text = "这四款软件“夯爆了”，而且全都不要钱！Mac软件推荐-2026年10月 https://b23.tv/AcrKTPv",
            ),
        )!!

        val fields = fieldsOf(bili)
        assertEquals("url", fields["source"]!!.jsonPrimitive.content)
        assertEquals("只取链接——标题交给服务端抓", "https://b23.tv/AcrKTPv", fields["value"]!!.jsonPrimitive.content)
        assertNull("不带标题键", fields["title"])

        // 紧贴链接的中英文收尾标点剥掉；链接后无空格直接接句子，在中文标点处截断
        assertEquals("https://example.com/a", ShareContentMapper.webURLFromText("这个不错，https://example.com/a，回头细看"))
        assertEquals("https://example.com/a", ShareContentMapper.webURLFromText("见（https://example.com/a）。"))
        assertEquals("英文句读", "https://example.com/a", ShareContentMapper.webURLFromText("nice, https://example.com/a, right?"))
        // 链接在前、中文句子在后且无空格——不能整段当成合法 URI 放行
        assertEquals("https://example.com/a", ShareContentMapper.webURLFromText("https://example.com/a，回头细看"))
        // 链接自身的未编码中文保留
        assertEquals("https://zh.wikipedia.org/wiki/人工智能", ShareContentMapper.webURLFromText("查：https://zh.wikipedia.org/wiki/人工智能，回头读"))
        // 成对括号属于链接本身，不剥
        assertEquals(
            "https://en.wikipedia.org/wiki/Foo_(bar)",
            ShareContentMapper.webURLFromText("wiki: https://en.wikipedia.org/wiki/Foo_(bar) ok"),
        )
        // 多个链接取第一个
        assertEquals("https://a.dev/1", ShareContentMapper.webURLFromText("https://a.dev/1 和 https://b.dev/2"))
    }

    @Test
    fun `text without a usable http link still maps to name`() {
        fun sourceOf(text: String) =
            fieldsOf(ShareContentMapper.map(ShareContentMapper.SharedContent(text = text))!!)["source"]!!.jsonPrimitive.content

        assertEquals("非 http(s) scheme 不算链接", "name", sourceOf("看这个 ftp://files.example.com/x"))
        assertEquals("scheme 头后面没内容", "name", sourceOf("协议头都没写全 https://"))
        assertEquals("host 都不成形", "name", sourceOf("https://例 子.测试/路径 有空格"))
    }

    @Test
    fun `image maps to imageData with fallback name`() {
        val bytes = byteArrayOf(0x89.toByte(), 0x50, 0x4E, 0x47)
        val named = ShareContentMapper.map(
            ShareContentMapper.SharedContent(imageData = bytes, fallbackName = "需求截图"),
        )!!
        assertEquals("imageData", fieldsOf(named)["source"]!!.jsonPrimitive.content)
        assertEquals("需求截图", fieldsOf(named)["value"]!!.jsonPrimitive.content)
        assertTrue("image 字节原样进 multipart 载荷", named.imageData!!.contentEquals(bytes))

        val unnamed = ShareContentMapper.map(
            ShareContentMapper.SharedContent(imageData = bytes),
        )!!
        assertEquals("无备用名用默认文案", "分享图片", fieldsOf(unnamed)["value"]!!.jsonPrimitive.content)
    }

    @Test
    fun `priority is url over image over text`() {
        val bytes = byteArrayOf(0x01)
        val urlFirst = ShareContentMapper.map(
            ShareContentMapper.SharedContent(url = "https://example.com/u", imageData = bytes, text = "文本"),
        )!!
        assertEquals("url", fieldsOf(urlFirst)["source"]!!.jsonPrimitive.content)

        // 显式 URL 缺席时图片胜出——文本里的 http(s) 不抢图片（图片 > 文本次序）
        val imageOverText = ShareContentMapper.map(
            ShareContentMapper.SharedContent(imageData = bytes, text = "https://example.com/t"),
        )!!
        assertEquals("imageData", fieldsOf(imageOverText)["source"]!!.jsonPrimitive.content)

        val nothing = ShareContentMapper.map(ShareContentMapper.SharedContent(text = "  "))
        assertNull("全部不可转换 → null（invalidItem，不静默丢）", nothing)
    }

    @Test
    fun `destDir is carried only when explicitly provided`() {
        val content = ShareContentMapper.SharedContent(text = "https://example.com/dest")

        val withDest = ShareContentMapper.map(content, destDir = "开发/工具")!!
        assertEquals("开发/工具", fieldsOf(withDest)["destDir"]!!.jsonPrimitive.content)

        val withoutDest = ShareContentMapper.map(content)!!
        assertFalse("未选目录不带键——服务端落 _inbox", fieldsOf(withoutDest).containsKey("destDir"))

        val blankDest = ShareContentMapper.map(content, destDir = "  ")!!
        assertFalse("空白目录视为未选", fieldsOf(blankDest).containsKey("destDir"))
    }

    // —— 来源条目 → 收藏载荷（修订 14：用户在来源详情页亲手点「收藏」才调）——

    /** 契约：与 Mac 端批量收录的 ImportCandidate.payload 同形——source=url、带标题 / 封面 / 来源标签、只收元数据 */
    @Test
    fun `source item maps to url capture with title cover tag and skipBodyExtraction`() {
        val mapped = ShareContentMapper.mapSourceItem(
            SourceItemDto(
                id = "bilibili:BV1xx411c7mD",
                title = "夹内视频",
                url = "https://www.bilibili.com/video/BV1xx411c7mD",
                isVideo = true,
                cover = "https://i0.hdslb.com/bfs/archive/BV1xx411c7mD.jpg",
                sourceTag = "B站收藏夹/前端教程",
            ),
        )

        val fields = fieldsOf(mapped)
        assertEquals("url", fields["source"]!!.jsonPrimitive.content)
        assertEquals("value = 条目 url", "https://www.bilibili.com/video/BV1xx411c7mD", fields["value"]!!.jsonPrimitive.content)
        assertEquals("title = 条目标题（清单里的比抓取的新鲜）", "夹内视频", fields["title"]!!.jsonPrimitive.content)
        assertEquals("cover = 封面 url", "https://i0.hdslb.com/bfs/archive/BV1xx411c7mD.jpg", fields["cover"]!!.jsonPrimitive.content)
        assertEquals(listOf("B站收藏夹/前端教程"), (fields["tags"] as JsonArray).map { it.jsonPrimitive.content })
        assertTrue("skipBodyExtraction = 只收元数据", fields["skipBodyExtraction"]!!.jsonPrimitive.boolean)
        assertNull("来源页收藏不选目录——服务端落 _inbox", fields["destDir"])
        assertNull("suggestedType 永不预设", fields["suggestedType"])
        assertNull("没有图片部件，multipart 只带 payload", mapped.imageData)
    }

    @Test
    fun `source item without cover omits the cover key`() {
        val mapped = ShareContentMapper.mapSourceItem(
            SourceItemDto(
                id = "dia:tabs:open",
                title = "打开的网址",
                url = "https://example.com/a",
                sourceTag = "Dia/Profile 1",
            ),
        )

        val fields = fieldsOf(mapped)
        assertEquals("url", fields["source"]!!.jsonPrimitive.content)
        assertEquals("https://example.com/a", fields["value"]!!.jsonPrimitive.content)
        assertEquals("打开的网址", fields["title"]!!.jsonPrimitive.content)
        assertFalse("没有封面不带 cover 键（不是空串）", fields.containsKey("cover"))
        assertEquals(listOf("Dia/Profile 1"), (fields["tags"] as JsonArray).map { it.jsonPrimitive.content })
        assertTrue(fields["skipBodyExtraction"]!!.jsonPrimitive.boolean)

        val blankCover = ShareContentMapper.mapSourceItem(
            SourceItemDto(id = "x", title = "t", url = "https://example.com/b", cover = "  ", sourceTag = "书签"),
        )
        assertFalse("空白封面视为没有", fieldsOf(blankCover).containsKey("cover"))
    }
}
