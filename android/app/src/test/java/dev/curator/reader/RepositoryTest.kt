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
import org.junit.Assert.assertNull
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

    private fun fixture(name: String): String =
        javaClass.classLoader!!.getResourceAsStream(name)!!.readBytes().decodeToString()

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

    // —— 来源目录（修订 14：Mac 上「同步」保存下来的列表，只读）——
    // 抽屉的「B 站」「Dia」不再走 items?source=（修订 13 的库过滤已撤），改读下面两个端点。

    @Test
    fun `sources decodes the source list in server order`() = runTest {
        server.enqueue(
            MockResponse().setBody(fixture("sources.json")).setHeader("Content-Type", "application/json")
        )

        val result = repository.sources()

        assertTrue(result.isSuccess)
        val request = server.takeRequest()
        assertEquals("/api/v1/sources", request.path)
        assertEquals("token 头由拦截器统一注入", "t0k3n", request.getHeader("X-Curator-Token"))
        val sources = result.getOrThrow().sources
        assertEquals(listOf("bilibili", "dia"), sources.map { it.id })
        assertEquals(listOf(true, false), sources.map { it.synced })
        assertEquals("清单 id 逐字解出（带冒号）", listOf("bilibili:folder:791", "bilibili:watchlater"), sources[0].shelves.map { it.id })
        assertTrue("没同步过 shelves 为空", sources[1].shelves.isEmpty())
    }

    @Test
    fun `source items url-encodes the shelf id and passes paging params`() = runTest {
        server.enqueue(
            MockResponse().setBody(fixture("source-items.json")).setHeader("Content-Type", "application/json")
        )

        // 清单 id 原样作为查询参数：冒号 / 斜杠 / 空格 / # 逐个百分号编码后出现在查询串里（Retrofit @Query 默认编码）
        val result = repository.sourceItems(source = "dia", shelf = "dia:bookmarks/Profile 1#10", page = 1)

        assertTrue(result.isSuccess)
        val request = server.takeRequest()
        assertEquals(
            "/api/v1/source-items?source=dia&shelf=dia%3Abookmarks%2FProfile%201%2310&page=1&pageSize=50",
            request.path,
        )
        assertEquals("夹内视频", result.getOrThrow().items[0].title)
    }

    @Test
    fun `items no longer carries a source filter`() = runTest {
        server.enqueue(
            MockResponse().setBody(
                """{"items":[],"page":{"page":1,"pageSize":50,"total":0,"totalPages":0}}"""
            ).setHeader("Content-Type", "application/json")
        )

        // 修订 14 撤掉了 items 的 source 参数：既有请求形状与加它之前零差异
        repository.items(dir = null, page = 1)

        assertEquals("/api/v1/items?page=1&pageSize=50", server.takeRequest().path)
    }

    @Test
    fun `sidebar happy path decodes scopes`() = runTest {
        server.enqueue(
            MockResponse().setBody(
                """{"scopes":[{"id":"all","title":"全部","count":3},{"id":"source:dia","title":"Dia","count":0}],
                    |"directories":{"title":"目录","items":[]},
                    |"tags":{"title":"标签","items":[{"tag":"稍后再看","count":1}]}}""".trimMargin()
            ).setHeader("Content-Type", "application/json")
        )

        val result = repository.sidebar()

        assertTrue(result.isSuccess)
        val request = server.takeRequest()
        assertEquals("/api/v1/sidebar", request.path)
        val sidebar = result.getOrThrow()
        assertEquals(listOf("all", "source:dia"), sidebar.scopes.map { it.id })
        assertEquals("Dia", sidebar.scopes[1].title)
        assertEquals("目录", sidebar.directories.title)
        assertEquals("标签", sidebar.tags.title)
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

    /** 连不上时说的话跟配对的 Mac 在哪种网络上走（2026-12-19）：飞连地址的 Mac 要提示「重连后地址会变」 */
    @Test
    fun `connection failure carries the message of the paired network`() = runTest {
        val deadServer = MockWebServer()
        deadServer.start()
        val deadPort = deadServer.port
        deadServer.shutdown()
        val feilian = ConnectionPayload(v = 1, host = "192.168.56.114", port = deadPort, token = "t")
        val deadRepository = LibraryRepository(ApiFactory.create(feilian), feilian.unreachableMessage)

        val result = deadRepository.tree()

        assertEquals(feilian.unreachableMessage, (result.exceptionOrNull() as? LibraryError.Unreachable)?.message)
    }

    /** 403：Mac 的「连接方式」与手机此刻所在的网对不上（2026-12-19）——转述服务端那句，并指向该去哪里改 */
    @Test
    fun `http 403 maps to forbidden network with the server reason`() = runTest {
        server.enqueue(
            MockResponse().setResponseCode(403)
                .setBody("""{"error":"forbidden-network","message":"只接受来自 Tailscale 网络的连接"}""")
        )

        val result = repository.tree()

        val error = result.exceptionOrNull() as? LibraryError.ForbiddenNetwork
        assertEquals("只接受来自 Tailscale 网络的连接", error?.reason)
        assertTrue("要指向 Mac 设置里的连接方式", error?.message.orEmpty().contains("连接方式"))
    }

    @Test
    fun `http 403 without a readable body still explains what to check`() = runTest {
        server.enqueue(MockResponse().setResponseCode(403).setBody("not json"))

        val result = repository.tree()

        val error = result.exceptionOrNull() as? LibraryError.ForbiddenNetwork
        assertNull("正文解不出时 reason 为空", error?.reason)
        assertTrue(error?.message.orEmpty().contains("连接方式"))
    }

    /** Mac 回的数据格式不认识（缺必填字段 / 类型不对）：报 Incompatible，不抛异常把 App 带崩 */
    @Test
    fun `unreadable payload is an Incompatible error not a crash`() = runTest {
        server.enqueue(
            MockResponse().setBody("""{"nodes":[{"name":"开发","count":"不是数字"}]}""")
                .setHeader("Content-Type", "application/json")
        )
        server.enqueue(
            MockResponse().setBody("""{"sources":[{"id":"bilibili"}]}""")
                .setHeader("Content-Type", "application/json")
        )

        val tree = repository.tree()
        val sources = repository.sources()

        assertTrue(tree.exceptionOrNull() is LibraryError.Incompatible)
        assertTrue("缺必填字段同样算格式不认识", sources.exceptionOrNull() is LibraryError.Incompatible)
    }
}
