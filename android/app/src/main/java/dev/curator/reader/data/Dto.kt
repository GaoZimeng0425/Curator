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
