package dev.curator.reader.data

import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonArray
import kotlinx.serialization.json.buildJsonObject
import java.net.URI

/**
 * 分享内容 → multipart 载荷映射（FR1.2 · 261122-android-share-capture）：
 * 纯函数、零 IO——载荷形状对齐服务端契约 C2（CapturePayload），Android 端零业务逻辑
 * （类型识别/判重/元数据全部在 Mac 端执行，A3）。
 *
 * 优先级 URL > 图片 > 文本（取第一个可转换项，全部不可转换返回 null）：
 * - 显式 URL 项 → source=url；
 * - 图片字节 → source=imageData（value 用 fallbackName）；
 * - 文本里的 http(s) 链接 → url（整段是链接，或「标题 + 链接」文本里的第一个链接），否则 name；
 * - suggestedType 永不预设（类型由服务端识别）。
 *
 * 另一个入口 [mapSourceItem]（修订 14）：来源目录里的一条 → 收藏载荷，同一个 CapturePayload 契约。
 */
object ShareContentMapper {

    /** ACTION_SEND extras 的已提取形态（Activity 层完成 URI/字节读取，这里不碰 IO） */
    data class SharedContent(
        val url: String? = null,
        val text: String? = null,
        val imageData: ByteArray? = null,
        /** 图片条的备用名（无则用默认文案），镜像 suggestedName ?? "分享图片" */
        val fallbackName: String? = null,
    )

    /** 映射产物：payload 部件 JSON + 可选 image 部件字节——multipart 组装在仓库层 */
    data class MappedCapture(
        val payloadJSON: String,
        val imageData: ByteArray?,
    )

    fun map(content: SharedContent, destDir: String? = null): MappedCapture? {
        val source: String
        val value: String
        val imageBytes: ByteArray?

        val url = content.url?.trim()?.takeIf { it.isNotEmpty() }
        if (url != null) {
            source = "url"
            value = url
            imageBytes = null
        } else if (content.imageData != null && content.imageData.isNotEmpty()) {
            source = "imageData"
            value = content.fallbackName?.trim()?.takeIf { it.isNotEmpty() } ?: "分享图片"
            imageBytes = content.imageData
        } else {
            val text = content.text?.trim()?.takeIf { it.isNotEmpty() } ?: return null
            val webURL = webURLFromText(text)
            if (webURL != null) {
                source = "url"
                value = webURL
            } else {
                source = "name"
                value = text
            }
            imageBytes = null
        }

        val json = buildJsonObject {
            put("source", JsonPrimitive(source))
            put("value", JsonPrimitive(value))
            // 可选 destDir（FR1.6）：仅分享面板目录选择时携带；缺省落 _inbox（服务端口径）
            if (!destDir.isNullOrBlank()) put("destDir", JsonPrimitive(destDir))
        }
        return MappedCapture(payloadJSON = json.toString(), imageData = imageBytes)
    }

    /**
     * 来源条目 → 收藏载荷（修订 14）：用户在来源详情页**亲手点「收藏」**才调，与分享收录走同一条
     * `POST /api/v1/capture`、同一个 [MappedCapture] 形状（multipart 组装仍在仓库层，不另写一套）。
     * 载荷与 Mac 端批量收录的 `ImportCandidate.payload` 同形：source=url、清单自带的标题 / 封面 /
     * 来源标签原样带过去（清单里的比抓取的新鲜）、`skipBodyExtraction = true`（只收元数据，正文留给
     * 「重新收集」）；没有封面就不带 cover 键。不带 destDir——落 `_inbox`（待整理）。
     */
    fun mapSourceItem(item: SourceItemDto): MappedCapture {
        val json = buildJsonObject {
            put("source", JsonPrimitive("url"))
            put("value", JsonPrimitive(item.url))
            put("title", JsonPrimitive(item.title))
            val cover = item.cover?.trim()?.takeIf { it.isNotEmpty() }
            if (cover != null) put("cover", JsonPrimitive(cover))
            put("tags", buildJsonArray { add(JsonPrimitive(item.sourceTag)) })
            put("skipBodyExtraction", JsonPrimitive(true))
        }
        return MappedCapture(payloadJSON = json.toString(), imageData = null)
    }

    /**
     * 文本判 URL（2026-11-23 修订，真机实锤）：整段文本是 http(s) URL → 原样；否则取文本内
     * **第一个** http(s) 链接。旧规则要求整段成 URI——B 站/新闻类 App 分享的是「标题 + 链接」
     * 一整段，全部落成无链接的技术栈笔记。链接以外的文字不带走（分不清干净标题和转发文案，
     * 标题交给服务端抓）；紧贴链接的中英文收尾标点剥掉；候选须成合法 URI 且带 host，否则按 name 走。
     */
    internal fun webURLFromText(text: String): String? {
        val trimmed = text.trim()
        // 整段须是干净链接：java.net.URI 容忍路径里的非 ASCII 字符，
        // 「链接 + 中文标点 + 句子」无空格时会被整段放行——含中文标点一律走候选提取。
        if (trimmed.none { it in CJK_PUNCT }) parseWebURI(trimmed)?.let { return it }
        val candidate = firstLinkCandidate(trimmed) ?: return null
        return parseWebURI(candidate)
    }

    private fun parseWebURI(raw: String): String? {
        val uri = runCatching { URI(raw) }.getOrNull() ?: return null
        val scheme = uri.scheme?.lowercase() ?: return null
        if (scheme != "http" && scheme != "https") return null
        if (uri.host.isNullOrBlank()) return null
        return uri.toString()
    }

    private val linkPattern = Regex("""https?://[^\s\u3000<>"“”]+""", RegexOption.IGNORE_CASE)

    /** 中文标点不可能出现在 URL 里——链接后紧跟的句子（无空格）在首个中文标点处截断 */
    private const val CJK_PUNCT = "，。！？；：、（）「」『』【】《》〈〉‘’…"

    /** 截断后紧贴链接末尾的英文句读 */
    private const val TRAILING = ".,;:!?"

    private fun firstLinkCandidate(text: String): String? {
        var candidate = linkPattern.find(text)?.value ?: return null
        val cut = candidate.indexOfFirst { it in CJK_PUNCT }
        if (cut >= 0) candidate = candidate.substring(0, cut)
        while (candidate.isNotEmpty()) {
            val last = candidate.last()
            // 成对括号属于链接本身（维基 `/Foo_(bar)`），只在失配时才当收尾剥掉
            val unbalancedCloser =
                (last == ')' && candidate.count { it == ')' } > candidate.count { it == '(' }) ||
                    (last == ']' && candidate.count { it == ']' } > candidate.count { it == '[' })
            if (last in TRAILING || unbalancedCloser) candidate = candidate.dropLast(1) else break
        }
        return candidate
    }
}
