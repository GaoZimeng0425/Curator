package dev.curator.reader

import dev.curator.reader.data.ApiFactory
import dev.curator.reader.data.ConnectionPayload
import dev.curator.reader.data.LibraryError
import dev.curator.reader.data.LibraryRepository
import dev.curator.reader.data.ReadApi
import kotlinx.coroutines.test.runTest
import okhttp3.mockwebserver.MockResponse
import okhttp3.mockwebserver.MockWebServer
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

/**
 * 仓库层契约（FR2.1/FR7.2）：MockWebServer 桩网络面（不 mock Retrofit 接口）——
 * happy path 解析 + HTTP 错误码到 LibraryError 的映射。
 */
class RepositoryTest {
    private lateinit var server: MockWebServer
    private lateinit var repository: LibraryRepository
    private lateinit var api: ReadApi

    private val payload = ConnectionPayload(v = 1, host = "127.0.0.1", port = 0, token = "t0k3n")

    @Before
    fun setUp() {
        server = MockWebServer()
        server.start()
        val connected = payload.copy(port = server.port)
        api = ApiFactory.create(connected)
        repository = LibraryRepository(api)
    }

    @After
    fun tearDown() {
        server.shutdown()
    }

    @Test
    fun `tree happy path decodes nodes`() = runTest {
        server.enqueue(
            MockResponse().setBody("""{"nodes":[{"name":"开发","path":"开发","count":2,"children":[]}]}""")
                .setHeader("Content-Type", "application/json")
        )

        val result = repository.tree()

        assertTrue(result.isSuccess)
        assertEquals(1, result.getOrThrow().nodes.size)
        assertEquals("开发", result.getOrThrow().nodes[0].name)
    }

    @Test
    fun `items happy path passes paging params`() = runTest {
        server.enqueue(
            MockResponse().setBody(
                """{"items":[],"page":{"page":2,"pageSize":50,"total":0,"totalPages":0}}"""
            ).setHeader("Content-Type", "application/json")
        )

        val result = repository.items(dir = "开发", page = 2)

        assertTrue(result.isSuccess)
        val request = server.takeRequest()
        assertEquals("/api/v1/items?dir=%E5%BC%80%E5%8F%91&page=2&pageSize=50", request.path)
        assertEquals("token 头由拦截器统一注入", "t0k3n", request.getHeader("X-Curator-Token"))
    }

    @Test
    fun `http 401 maps to unauthorized`() = runTest {
        server.enqueue(MockResponse().setResponseCode(401).setBody("""{"error":"unauthorized"}"""))

        val result = repository.tree()

        val error = result.exceptionOrNull()
        assertTrue("必须是 LibraryError.Unauthorized，实际 $error", error is LibraryError.Unauthorized)
    }

    @Test
    fun `http 404 maps to notFound`() = runTest {
        server.enqueue(MockResponse().setResponseCode(404).setBody("""{"error":"not-found"}"""))

        val result = repository.item("00000000")

        assertTrue(result.exceptionOrNull() is LibraryError.NotFound)
    }

    @Test
    fun `http 500 maps to server error`() = runTest {
        server.enqueue(MockResponse().setResponseCode(500).setBody("""{"error":"server-error"}"""))

        val result = repository.tree()

        val error = result.exceptionOrNull() as? LibraryError.Server
        assertEquals(500, error?.code)
    }

    @Test
    fun `connection refused maps to unreachable`() = runTest {
        // 已关闭的端口：服务器先起再关，拿一个必然不可达的 endpoint
        val deadServer = MockWebServer()
        deadServer.start()
        val deadPort = deadServer.port
        deadServer.shutdown()
        val deadApi = ApiFactory.create(payload.copy(port = deadPort))
        val deadRepository = LibraryRepository(deadApi)

        val result = deadRepository.tree()

        assertTrue(
            "连接失败必须是 LibraryError.Unreachable，实际 ${result.exceptionOrNull()}",
            result.exceptionOrNull() is LibraryError.Unreachable,
        )
    }
}
