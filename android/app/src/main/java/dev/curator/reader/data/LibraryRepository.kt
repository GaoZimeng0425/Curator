package dev.curator.reader.data

import kotlinx.serialization.SerializationException
import kotlinx.serialization.json.Json
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.MultipartBody
import okhttp3.OkHttpClient
import okhttp3.RequestBody.Companion.toRequestBody
import retrofit2.HttpException
import retrofit2.Retrofit
import com.jakewharton.retrofit2.converter.kotlinx.serialization.asConverterFactory
import java.io.IOException

/**
 * 仓库错误分类（FR7.2/NFR3）：端侧唯一错误面——每类都对应可操作的用户路径。
 */
sealed class LibraryError(message: String) : Exception(message) {
    /** Mac 不可达（睡眠/关机/不在网）——错误屏 + 重试/改配置 */
    class Unreachable(cause: Throwable? = null) :
        LibraryError("无法连接 Curator——请确认 Mac 在线，且两台设备在同一个网络里（Tailscale、飞连或局域网）")

    /** token 吊销/服务重置——重新扫码 */
    class Unauthorized : LibraryError("访问被拒——token 已失效，请重新扫码配对")

    /** token 对，但 Mac 那个地址不放行现在这种来源 */
    class ForbiddenSource : LibraryError("Mac 不放行来自这个网络的连接——请让两台设备连同一个网络（Tailscale、飞连或局域网）")

    /** 条目/资源不存在（含已删除条目的图片） */
    class NotFound : LibraryError("条目不存在（可能已在 Mac 端移除）")

    /** 其它服务端错误 */
    class Server(val code: Int) : LibraryError("服务异常（HTTP $code）——请重试")

    /**
     * Mac 回的数据格式不认识（2026-12-01）：多半是 Mac 更新了、手机 App 还是旧版。
     * 此前解析失败的异常没人接，整个 App 闪退且反复闪退；现在报错、留在错误屏
     */
    class Incompatible(cause: Throwable? = null) :
        LibraryError("数据格式不认识——Mac 端的 Curator 比手机 App 新，请更新手机 App")
}

/**
 * 仓库层（FR2/FR7.2）：ReadApi 的薄包装——唯一职责是把 HTTP/IO 异常折叠成
 * LibraryError 分类（Result 值返回，UI 按类型分流错误屏）。
 * 测试注入 MockWebServer 下的 ReadApi（不 mock Retrofit 接口本身）。
 */
class LibraryRepository(private val route: ApiRoute) {

    /** 地址固定的一份 API，测试用 */
    constructor(api: ReadApi) : this(object : ApiRoute {
        override suspend fun api() = api
    })

    /** 手机换了网：下一次取数前重新找连得上的地址 */
    fun recheck() = route.recheck()

    suspend fun tree(): Result<TreeResponse> = catching { api -> api.tree() }

    suspend fun items(
        dir: String?,
        page: Int,
        pageSize: Int = DEFAULT_PAGE_SIZE,
        tag: String? = null,
        starred: Boolean? = null,
        status: String? = null,
    ): Result<ItemsResponse> = catching { api -> api.items(dir, page, pageSize, tag, starred, status) }

    // —— 来源目录（修订 14）：读 Mac 上「同步」保存下来的列表。只读——这里没有任何收进库的方法 ——
    // （撤掉了修订 13 的 items?source= 过滤：抽屉的「B 站」「Dia」两行不再是库过滤，而是进来源列表页）

    /** 来源清单：哪些来源、各自有哪些清单（没同步过的来源 shelves 为空） */
    suspend fun sources(): Result<SourcesResponse> = catching { api -> api.sources() }

    /** 某一页清单的条目；shelf 为清单 id 原样（查询串编码由 Retrofit 做）。404 → NotFound（来源没同步过 / 清单不存在） */
    suspend fun sourceItems(source: String, shelf: String, page: Int, pageSize: Int = DEFAULT_PAGE_SIZE): Result<SourceItemsResponse> =
        catching { api -> api.sourceItems(source, shelf, page, pageSize) }

    /** 标签全集+计数（FR4.1 · 261122-android-share-capture 增补批）。抽屉标签组自修订 13 起改读
     *  sidebar，本方法保留为服务端 /api/v1/tags 的只读面对照，App 内暂无调用方 */
    suspend fun tags(): Result<TagsResponse> = catching { api -> api.tags() }

    /** 侧栏结构（修订 13）：抽屉数据源，与 Mac 侧栏同构——顺序/标题/计数由服务端给 */
    suspend fun sidebar(): Result<SidebarResponse> = catching { api -> api.sidebar() }

    suspend fun item(id: String): Result<ItemDetail> = catching { api -> api.item(id) }

    /** Wiki 页列表（2026-12-01：Mac 能看的手机也要能看） */
    suspend fun wikiPages(): Result<WikiPagesResponse> = catching { api -> api.wikiPages() }

    /** 一页 Wiki；没有这一页 → NotFound */
    suspend fun wikiPage(slug: String): Result<WikiPageDto> = catching { api -> api.wikiPage(slug) }

    suspend fun search(query: String, page: Int, pageSize: Int = DEFAULT_PAGE_SIZE): Result<SearchResponse> =
        catching { api -> api.search(query, page, pageSize) }

    // —— 手机写面（261122-android-share-capture，FR1.3/FR2.2） ——

    /**
     * 提交收录（FR1.5：单次尝试、零队列零缓存零重试；异常折叠同四类 LibraryError）。
     * mapped.payloadJSON 已含可选 destDir（分享面板目录选择，FR1.6）；
     * image 字节为空部件省略——与回环 /capture 的 multipart 形状一致。
     */
    suspend fun submitCapture(mapped: ShareContentMapper.MappedCapture): Result<CaptureOutcome> =
        catching { api ->
            val payloadPart = MultipartBody.Part.createFormData(
                "payload", "payload",
                mapped.payloadJSON.toByteArray()
                    .toRequestBody("application/json".toMediaType()),
            )
            val imagePart = mapped.imageData?.let { bytes ->
                MultipartBody.Part.createFormData(
                    "image", "image",
                    bytes.toRequestBody("application/octet-stream".toMediaType()),
                )
            }
            api.capture(payloadPart, imagePart)
        }

    /** 移动条目（FR3.1）：destDir 相对资料库根——服务端建目录（唯一口子）/拒 `..` 与绝对路径 */
    suspend fun moveTo(id: String, destDir: String): Result<MoveResult> =
        catching { api -> api.move(MoveRequest(id = id, destDir = destDir)) }

    private suspend fun <T> catching(block: suspend (ReadApi) -> T): Result<T> = try {
        val api = route.api()
        try {
            Result.success(block(api))
        } catch (e: IOException) {
            route.lost(api)
            throw e
        }
    } catch (e: HttpException) {
        Result.failure(mapHttp(e))
    } catch (e: IOException) {
        Result.failure(LibraryError.Unreachable(e))
    } catch (e: SerializationException) {
        // 缺字段、类型不对、枚举值不认识：报错，不让异常一路抛到界面把 App 带崩
        Result.failure(LibraryError.Incompatible(e))
    }

    companion object {
        /** 与服务端默认同值（FR1.3：50/页口径） */
        const val DEFAULT_PAGE_SIZE = 50

        private fun mapHttp(e: HttpException): LibraryError = when (e.code()) {
            401 -> LibraryError.Unauthorized()
            403 -> LibraryError.ForbiddenSource()
            404 -> LibraryError.NotFound()
            else -> LibraryError.Server(e.code())
        }
    }
}

/**
 * API 工厂：按连接配置组装 OkHttp（token 头统一注入）+ Retrofit。
 * baseUrl 尾斜杠必需（Retrofit 约束），路径一律相对 api/v1/...。
 */
object ApiFactory {
    private val json = Json { ignoreUnknownKeys = true }

    /** 换地址时会建好几份 API，线程池和连接池共用这一个 */
    private val shared = OkHttpClient()

    fun create(payload: ConnectionPayload): ReadApi {
        val client = shared.newBuilder()
            .addInterceptor { chain ->
                chain.proceed(
                    chain.request().newBuilder()
                        .header("X-Curator-Token", payload.token)
                        .build()
                )
            }
            .build()
        return Retrofit.Builder()
            .baseUrl("http://${payload.host}:${payload.port}/")
            .client(client)
            .addConverterFactory(json.asConverterFactory("application/json".toMediaType()))
            .build()
            .create(ReadApi::class.java)
    }
}

/**
 * 分页游标纯函数（FR1.3 客户端口径）：滚动加载的判定唯一来源。
 */
object Pagination {
    /** 还有下一页 = 已取页码 < 总页数（totalPages=0 的空列表恒 false） */
    fun hasMore(page: Int, totalPages: Int): Boolean = page < totalPages

    fun nextPage(page: Int): Int = page + 1
}
