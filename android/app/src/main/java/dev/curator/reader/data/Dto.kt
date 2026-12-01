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
    /** 所在目录（"_inbox" = 待整理，"" = 根目录）；旧服务端不给 = null */
    val dir: String? = null,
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

// —— 侧栏 DTO（修订 13：抽屉与 Mac 侧栏同构）——
// GET /api/v1/sidebar 200 响应，键名与服务端逐字一致：顺序、标题、计数全由服务端给，端侧照着画。
// scopes 行的 id 只有四种取值——all / starred / inbox / source:<raw>（raw 是来源 id，如 bilibili / dia，
// 修订 14 起进来源列表页，作 sources / source-items 的 source 参数）；端侧不认识的 id 不渲染。
// 节点与标签单项复用 TreeNode / TagCount（与 tree / tags 端点同形）。
// 不写泛型类：kotlinx + Retrofit 转换器对泛型属性的 serializer 推导有坑，目录/标签各写一个具体类。

/** GET /api/v1/sidebar 顶部单行（全部 / 星标 / 待整理 / 来源）：id 决定点击行为，title 与 count 只管显示 */
@Serializable
data class ScopeEntry(
    val id: String,
    val title: String,
    val count: Int,
)

/** GET /api/v1/sidebar「目录」组：分组标题 + 文件夹树 */
@Serializable
data class DirectorySection(
    val title: String,
    val items: List<TreeNode>,
)

/** GET /api/v1/sidebar「标签」组：分组标题 + 标签计数 */
@Serializable
data class TagSection(
    val title: String,
    val items: List<TagCount>,
)

/** GET /api/v1/sidebar 200 响应：手机抽屉结构的唯一来源 */
@Serializable
data class SidebarResponse(
    val scopes: List<ScopeEntry>,
    val directories: DirectorySection,
    val tags: TagSection,
)

// —— 来源目录 DTO（修订 14：来源目录 = Mac 上「同步」保存下来的列表，只读）——
// GET /api/v1/sources、GET /api/v1/source-items 的响应，键名与服务端逐字一致。
// 「同步」只在 Mac 上做（把 B 站 / Dia 的清单拉成最新的并存成本地快照）；手机端只是读这份快照——
// 这里没有任何「收进库」的含义，收藏是用户在详情页里亲手点的那一下（POST /capture）。

/** GET /api/v1/sources 单个来源：Mac 上同步过才有清单（shelves），没同步过 shelves 是空数组 */
@Serializable
data class SourceEntry(
    val id: String,
    val title: String,
    val synced: Boolean,
    val shelves: List<SourceShelfDto> = emptyList(),
    /** B 站登录过期 / 没登录：Mac 上换成登录入口、不列清单，这里照样（shelves 是空的）；旧服务端不给 = false */
    val loginRequired: Boolean = false,
    /** 上一次同步没做成的原因（与 Mac 底部胶囊同一句）；null = 做成了或还没同步过 */
    val syncFailure: String? = null,
)

/** 来源下的一页清单（收藏夹 / 稍后再看 / 书签栏 / 打开的网址…）；id 里带冒号、#、斜杠等字符，查询时原样传 */
@Serializable
data class SourceShelfDto(
    val id: String,
    val title: String,
    val count: Int,
)

/** GET /api/v1/sources 200 响应：顺序固定（bilibili、dia），端侧照着画、不排序 */
@Serializable
data class SourcesResponse(
    val sources: List<SourceEntry> = emptyList(),
)

/**
 * 清单里的一条（一个视频或一个网址）：只有元数据、没有正文。
 * inLibrary = 已经在库里——那时 libraryItemID 有值（8 位小写 hex），可以直接打开库里那条。
 */
@Serializable
data class SourceItemDto(
    val id: String,
    val title: String,
    val url: String,
    val isVideo: Boolean = false,
    val summary: String? = null,
    val cover: String? = null,
    /** 视频：UP 主 */
    val author: String? = null,
    /** 视频：秒 */
    val duration: Int? = null,
    /** 来源标签（收藏后落进 tags，如「B站收藏夹/前端教程」） */
    val sourceTag: String,
    /** 收藏夹里的子文件夹路径 / 打开的网址所在的 Space */
    val origin: String? = null,
    val inLibrary: Boolean = false,
    val libraryItemID: String? = null,
)

/** GET /api/v1/source-items 200 响应 */
@Serializable
data class SourceItemsResponse(
    val items: List<SourceItemDto> = emptyList(),
    val page: PageMeta,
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

/**
 * capture 响应内嵌的最小条目引用（与回环 /capture 的 item 字段逐一同名）。
 * id 可选：服务端带上就是库里那条的 id——来源页收藏后拿它回填 libraryItemID；不带则为 null。
 */
@Serializable
data class ItemRef(
    val canonicalKey: String,
    val type: String,
    val title: String,
    val url: String = "",
    val id: String? = null,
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

// —— Wiki 页（2026-12-01：Mac 能看的手机也要能看）——
// GET /api/v1/wiki、GET /api/v1/wiki/{slug} 的响应，键名与服务端 RemoteReadModels 逐字一致。
// 页是 agent 读了条目之后写的综述；markdown 由 Mac 渲染好（条目引用已是 curator-item://<id> 链接）。

/** 页列表的一项；updated = epoch 秒 */
@Serializable
data class WikiPageSummaryDto(
    val slug: String,
    val title: String,
    val summary: String = "",
    val updated: Long,
    val refCount: Int = 0,
)

@Serializable
data class WikiPagesResponse(
    val pages: List<WikiPageSummaryDto> = emptyList(),
)

/** 页里引用的一条：库里没有了 inLibrary = false、title = null */
@Serializable
data class WikiPageRefDto(
    val id: String,
    val title: String? = null,
    val inLibrary: Boolean = false,
)

@Serializable
data class WikiPageDto(
    val slug: String,
    val title: String,
    val summary: String = "",
    val updated: Long,
    val markdown: String,
    val refs: List<WikiPageRefDto> = emptyList(),
)
