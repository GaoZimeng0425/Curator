package dev.curator.reader.data

import okhttp3.MultipartBody
import okhttp3.ResponseBody
import retrofit2.http.Body
import retrofit2.http.GET
import retrofit2.http.Headers
import retrofit2.http.Multipart
import retrofit2.http.POST
import retrofit2.http.Part
import retrofit2.http.Path
import retrofit2.http.Query

/**
 * 只读 API 面（FR1.2/FR1.3）+ 手机写面两路由（FR1.3/FR2.2，261122-android-share-capture）：
 * 对齐 macOS RemoteReadRouter 的 /api/v1/ 命名空间。token 经 OkHttp 拦截器统一注入
 * （ApiFactory），业务层不散落；写路由另带 `X-Curator: 1` 通道头（与回环 /capture
 * 同一结构性门槛，服务端缺失与错 token 同判 401）。
 */
interface ReadApi {
    @GET("api/v1/tree")
    suspend fun tree(): TreeResponse

    @GET("api/v1/items")
    suspend fun items(
        @Query("dir") dir: String? = null,
        @Query("page") page: Int = 1,
        @Query("pageSize") pageSize: Int = 50,
        // 浏览维度过滤（FR4.1 · 261122-android-share-capture 增补批）：与分页正交；
        // null = 不带该键（与既有请求形状零差异）
        @Query("tag") tag: String? = null,
        @Query("starred") starred: Boolean? = null,
        @Query("status") status: String? = null,
    ): ItemsResponse

    // —— 来源目录（修订 14：Mac 上「同步」保存下来的列表，只读；收藏另走下面的 capture）——

    /** 来源清单：哪些来源、各自有哪些清单（顺序 / 标题 / 计数全由服务端给） */
    @GET("api/v1/sources")
    suspend fun sources(): SourcesResponse

    /**
     * 某一页清单的条目。shelf 传清单 id 原样（如 `dia:bookmarks/Profile 1#10`，带冒号 / # / 斜杠 / 空格），
     * 查询串编码由 Retrofit `@Query` 做（encoded=false → 逐个百分号编码）。
     * source 非法 → 400；来源没同步过 / 清单不存在 → 404（body 不解析，仓库层按 LibraryError 折叠）。
     */
    @GET("api/v1/source-items")
    suspend fun sourceItems(
        @Query("source") source: String,
        @Query("shelf") shelf: String,
        @Query("page") page: Int = 1,
        @Query("pageSize") pageSize: Int = 50,
    ): SourceItemsResponse

    /** 标签全集+计数（FR4.1）：count 降序，服务端定序 */
    @GET("api/v1/tags")
    suspend fun tags(): TagsResponse

    /** 侧栏结构（修订 13：手机抽屉与 Mac 侧栏同构）：scopes 行 + 目录组 + 标签组，顺序/标题/计数由服务端给 */
    @GET("api/v1/sidebar")
    suspend fun sidebar(): SidebarResponse

    @GET("api/v1/items/{id}")
    suspend fun item(@Path("id") id: String): ItemDetail

    /** Wiki 页列表（2026-12-01）：更新时间倒序，服务端定序 */
    @GET("api/v1/wiki")
    suspend fun wikiPages(): WikiPagesResponse

    /** 一页 Wiki；页名含中文，Retrofit 的 @Path 逐个百分号编码 */
    @GET("api/v1/wiki/{slug}")
    suspend fun wikiPage(@Path("slug") slug: String): WikiPageDto

    @GET("api/v1/search")
    suspend fun search(
        @Query("q") query: String,
        @Query("page") page: Int = 1,
        @Query("pageSize") pageSize: Int = 50,
    ): SearchResponse

    @GET("api/v1/images/{id}")
    suspend fun image(@Path("id") id: String, @Query("kind") kind: String = "cover"): ResponseBody

    // —— 手机写面（协议形状与回环 /capture 完全一致：multipart payload+image） ——

    /** 提交收录：payload JSON 部件 + 可选 image 二进制部件（部件名与文件名由调用方构造） */
    @Headers("X-Curator: 1")
    @Multipart
    @POST("api/v1/capture")
    suspend fun capture(
        @Part payload: MultipartBody.Part,
        @Part image: MultipartBody.Part?,
    ): CaptureOutcome

    /** 移动条目到指定目录（语义与 Mac 端 MCP move 一致） */
    @Headers("X-Curator: 1")
    @POST("api/v1/move")
    suspend fun move(@Body request: MoveRequest): MoveResult
}
