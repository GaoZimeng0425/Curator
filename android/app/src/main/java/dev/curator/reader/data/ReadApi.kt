package dev.curator.reader.data

import okhttp3.ResponseBody
import retrofit2.http.GET
import retrofit2.http.Path
import retrofit2.http.Query

/**
 * 只读 API 面（FR1.2/FR1.3）：五端点对齐 macOS RemoteReadRouter 的 /api/v1/ 命名空间。
 * token 经 OkHttp 拦截器统一注入（ApiFactory），业务层不散落。
 */
interface ReadApi {
    @GET("api/v1/tree")
    suspend fun tree(): TreeResponse

    @GET("api/v1/items")
    suspend fun items(
        @Query("dir") dir: String? = null,
        @Query("page") page: Int = 1,
        @Query("pageSize") pageSize: Int = 50,
    ): ItemsResponse

    @GET("api/v1/items/{id}")
    suspend fun item(@Path("id") id: String): ItemDetail

    @GET("api/v1/search")
    suspend fun search(
        @Query("q") query: String,
        @Query("page") page: Int = 1,
        @Query("pageSize") pageSize: Int = 50,
    ): SearchResponse

    @GET("api/v1/images/{id}")
    suspend fun image(@Path("id") id: String, @Query("kind") kind: String = "cover"): ResponseBody
}
