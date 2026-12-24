package dev.curator.reader

import dev.curator.reader.data.ConnectionPayload
import dev.curator.reader.data.LibraryError
import dev.curator.reader.data.LibraryRepository
import dev.curator.reader.data.PairedRoute
import dev.local.remotelink.client.Dialer
import dev.local.remotelink.core.Endpoint
import java.util.concurrent.CopyOnWriteArrayList
import kotlin.time.Duration.Companion.seconds
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.runBlocking
import okhttp3.mockwebserver.Dispatcher
import okhttp3.mockwebserver.MockResponse
import okhttp3.mockwebserver.MockWebServer
import okhttp3.mockwebserver.RecordedRequest
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** 一份配对几个地址，用现在连得上的那个 */
class PairedRouteTest {
    private val servers = mutableListOf<MockWebServer>()
    private val moves = CopyOnWriteArrayList<ConnectionPayload>()

    @After
    fun tearDown() = servers.forEach { it.shutdown() }

    /** 与 Mac 端一样：没带 token 回 401 {"error":"unauthorized"}；带了的回 [status] */
    private fun mac(status: Int = 200) = server { request ->
        if (request.getHeader("X-Curator-Token").isNullOrEmpty()) {
            MockResponse().setResponseCode(401).setBody("""{"error":"unauthorized"}""")
        } else {
            MockResponse().setResponseCode(status).setBody("""{"nodes":[]}""")
        }
    }

    private fun server(answer: (RecordedRequest) -> MockResponse) = MockWebServer().also {
        it.dispatcher = object : Dispatcher() {
            override fun dispatch(request: RecordedRequest) = answer(request)
        }
        it.start()
        servers += it
    }

    private fun MockWebServer.tokensReceived() = List(requestCount) { takeRequest().getHeader("X-Curator-Token").orEmpty() }

    /** 先起再关，拿一个一定没人听的端口 */
    private fun deadPort(): Int = MockWebServer().run {
        start()
        port.also { shutdown() }
    }

    private fun route(vararg ports: Int): PairedRoute {
        val others = ports.drop(1).map { checkNotNull(Endpoint.of("127.0.0.1", it)) }
        return PairedRoute(ConnectionPayload(1, "127.0.0.1", ports[0], "t0k3n", others), Dialer(2.seconds)) { moves += it }
    }

    @Test
    fun `moves to the address that answers and remembers it`() = runBlocking {
        val mac = mac()
        val dead = deadPort()
        val route = route(dead, mac.port)

        assertTrue(LibraryRepository(route).tree().isSuccess)

        assertEquals(mac.port, route.payload.port)
        assertEquals("原来的地址留着，回到那种网时还用得上", listOf(dead), route.payload.others.map { it.port })
        assertEquals(listOf(route.payload), moves.toList())
        assertEquals("先认机器，再给 token", listOf("", "t0k3n", "t0k3n"), mac.tokensReceived())
    }

    /** 换到别的 Wi‑Fi，同一个私网地址是别人的设备：不把 token 给它，接着试后面的 */
    @Test
    fun `never hands the token to a stranger`() = runBlocking {
        val page = server { MockResponse().setBody("<html>router</html>") }
        val login = server { MockResponse().setResponseCode(401).setBody("login required") }
        val mac = mac()
        val route = route(page.port, login.port, mac.port)

        assertTrue(LibraryRepository(route).tree().isSuccess)

        assertEquals(mac.port, route.payload.port)
        assertEquals(listOf(""), page.tokensReceived())
        assertEquals(listOf(""), login.tokensReceived())
    }

    /** 用着用着断了：这一次如实报错，下一次取数前换过去 */
    @Test
    fun `switches on the next request after losing the address`() = runBlocking {
        val first = mac()
        val second = mac()
        val route = route(first.port, second.port)
        val library = LibraryRepository(route)
        assertTrue(library.tree().isSuccess)
        assertTrue("第一个连得上就不换", moves.isEmpty())

        first.shutdown()
        assertTrue(library.tree().exceptionOrNull() is LibraryError.Unreachable)
        assertTrue(library.tree().isSuccess)
        assertEquals(second.port, route.payload.port)
    }

    /** 打开 App 时树、侧栏、列表一起取：全都连不上只试一轮，不排着队各试一轮 */
    @Test
    fun `requests waiting together share one failed round`() = runBlocking {
        // 不放行来源的 Mac 不算连得上，又数得出被试了几次
        val refusing = mac(status = 403)
        val library = LibraryRepository(route(refusing.port, deadPort()))

        val results = List(3) { async { library.tree() } }.awaitAll()

        assertTrue(results.all { it.exceptionOrNull() is LibraryError.Unreachable })
        assertEquals("认机器一次、带 token 一次", 2, refusing.requestCount)
        library.tree()
        assertEquals("后面再取会重新试", 4, refusing.requestCount)
    }

    @Test
    fun `a revoked token is reported as such`() = runBlocking {
        val library = LibraryRepository(route(deadPort(), mac(status = 401).port))
        assertTrue(library.tree().exceptionOrNull() is LibraryError.Unauthorized)
    }

    /** 服务出错也是连上了：报服务出错，不说连不上 */
    @Test
    fun `a failing server still counts as reachable`() = runBlocking {
        val library = LibraryRepository(route(deadPort(), mac(status = 500).port))
        assertEquals(500, (library.tree().exceptionOrNull() as? LibraryError.Server)?.code)
    }

    /** 换成 remote-link 之前配对的只有一个地址：不多发探测请求 */
    @Test
    fun `a single address is used directly`() = runBlocking {
        val mac = mac()
        assertTrue(LibraryRepository(route(mac.port)).tree().isSuccess)
        assertEquals(1, mac.requestCount)
    }
}
