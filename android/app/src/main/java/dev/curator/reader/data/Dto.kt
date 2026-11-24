package dev.curator.reader.data

import kotlinx.serialization.Serializable

/**
 * 只读面 DTO（FR2.1）：字段名与服务端 RemoteReadModels（JSON camelCase）逐一同名——
 * 改动即两侧同步的契约面。created 一律 Unix 秒。
 */

@Serializable
data class TreeResponse(val nodes: List<TreeNode>)

@Serializable
data class TreeNode(
    val name: String,
    val path: String,
    val count: Int,
    val children: List<TreeNode> = emptyList(),
)

@Serializable
data class ItemSummary(
    val id: String,
    val title: String,
    val url: String? = null,
    val site: String? = null,
    val type: String,
    val tags: List<String> = emptyList(),
    val starred: Boolean = false,
    val created: Long,
    val description: String? = null,
    val cover: String? = null,
    val hasImage: Boolean = false,
    val status: String? = null,
    val author: String? = null,
    val duration: Int? = null,
)

@Serializable
data class PageMeta(
    val page: Int,
    val pageSize: Int,
    val total: Int,
    val totalPages: Int,
)

@Serializable
data class ItemsResponse(
    val items: List<ItemSummary>,
    val page: PageMeta,
)

@Serializable
data class ItemDetail(
    val id: String,
    val title: String,
    val url: String? = null,
    val site: String? = null,
    val type: String,
    val tags: List<String> = emptyList(),
    val starred: Boolean = false,
    val created: Long,
    val description: String? = null,
    val cover: String? = null,
    val hasImage: Boolean = false,
    val status: String? = null,
    val author: String? = null,
    val duration: Int? = null,
    val combo: List<String> = emptyList(),
    val note: String = "",
    val body: String = "",
)

@Serializable
data class SearchResponse(
    val items: List<ItemSummary>,
    val page: PageMeta,
)

// —— 浏览维度 DTO（261122-android-share-capture 增补批，FR4.1）——
// 与服务端 RemoteReadModels.TagsResponse/TagCount 逐字段同名。

/** GET /api/v1/tags 单项：tag 名 + 全库计数 */
@Serializable
data class TagCount(
    val tag: String,
    val count: Int,
)

/** GET /api/v1/tags 200 响应：count 降序（同数字典序，服务端定序） */
@Serializable
data class TagsResponse(
    val tags: List<TagCount> = emptyList(),
)

// —— 手机写面 DTO（261122-android-share-capture，FR1.3/FR2.2）——
// 与服务端逐字段同名：capture 响应=回环 /capture 冻结形状（CaptureRequestPipeline
// 唯一形状）；move 请求/响应=RemoteReadModels.MoveRequest/MoveResult。

/** POST /api/v1/capture 200 响应：{"outcome":"created"|"existing","item":ItemRef} */
@Serializable
data class CaptureOutcome(
    val outcome: String,
    val item: ItemRef,
) {
    val isExisting: Boolean get() = outcome == "existing"
}

/** capture 响应内嵌的最小条目引用（与回环 /capture 的 item 字段逐一同名） */
@Serializable
data class ItemRef(
    val canonicalKey: String,
    val type: String,
    val title: String,
    val url: String = "",
)

/** POST /api/v1/move 请求体 */
@Serializable
data class MoveRequest(
    val id: String,
    val destDir: String,
)

/** POST /api/v1/move 200 响应：path 为相对资料库根的落点路径 */
@Serializable
data class MoveResult(
    val moved: Boolean,
    val path: String,
)
