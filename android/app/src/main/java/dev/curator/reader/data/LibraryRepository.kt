package dev.curator.reader.data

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
        LibraryError("无法连接 Curator——请确认 Mac 在线且两台设备都在 Tailscale 网络")

    /** token 吊销/服务重置——重新扫码 */
    class Unauthorized : LibraryError("访问被拒——token 已失效，请重新扫码配对")

    /** 条目/资源不存在（含已删除条目的图片） */
    class NotFound : LibraryError("条目不存在（可能已在 Mac 端移除）")

    /** 其它服务端错误 */
    class Server(val code: Int) : LibraryError("服务异常（HTTP $code）——请重试")
}

/**
 * 仓库层（FR2/FR7.2）：ReadApi 的薄包装——唯一职责是把 HTTP/IO 异常折叠成
 * LibraryError 分类（Result 值返回，UI 按类型分流错误屏）。
 * 测试注入 MockWebServer 下的 ReadApi（不 mock Retrofit 接口本身）。
 */
class LibraryRepository(private val api: ReadApi) {

    suspend fun tree(): Result<TreeResponse> = catching { api.tree() }

    suspend fun items(
        dir: String?,
        page: Int,
        pageSize: Int = DEFAULT_PAGE_SIZE,
        tag: String? = null,
        starred: Boolean? = null,
        status: String? = null,
    ): Result<ItemsResponse> = catching { api.items(dir, page, pageSize, tag, starred, status) }

    /** 标签全集+计数（FR4.1 · 261122-android-share-capture 增补批）：抽屉「浏览」段数据源 */
    suspend fun tags(): Result<TagsResponse> = catching { api.tags() }

    suspend fun item(id: String): Result<ItemDetail> = catching { api.item(id) }

    suspend fun search(query: String, page: Int, pageSize: Int = DEFAULT_PAGE_SIZE): Result<SearchResponse> =
        catching { api.search(query, page, pageSize) }

    // —— 手机写面（261122-android-share-capture，FR1.3/FR2.2） ——

    /**
     * 提交收录（FR1.5：单次尝试、零队列零缓存零重试；异常折叠同四类 LibraryError）。
     * mapped.payloadJSON 已含可选 destDir（分享面板目录选择，FR1.6）；
     * image 字节为空部件省略——与回环 /capture 的 multipart 形状一致。
     */
    suspend fun submitCapture(mapped: ShareContentMapper.MappedCapture): Result<CaptureOutcome> =
        catching {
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
        catching { api.move(MoveRequest(id = id, destDir = destDir)) }

    companion object {
        /** 与服务端默认同值（FR1.3：50/页口径） */
        const val DEFAULT_PAGE_SIZE = 50

        private inline fun <reified T> catching(block: () -> T): Result<T> = try {
            Result.success(block())
        } catch (e: HttpException) {
            Result.failure(mapHttp(e))
        } catch (e: IOException) {
            Result.failure(LibraryError.Unreachable(e))
        }

        private fun mapHttp(e: HttpException): LibraryError = when (e.code()) {
            401 -> LibraryError.Unauthorized()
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

    fun create(payload: ConnectionPayload): ReadApi {
        val client = OkHttpClient.Builder()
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
