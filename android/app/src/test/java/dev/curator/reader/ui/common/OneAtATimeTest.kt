package dev.curator.reader.ui.common

import coil.network.HttpException
import java.net.SocketTimeoutException
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import okhttp3.Protocol
import okhttp3.Request
import okhttp3.Response
import org.junit.Assert.assertEquals
import org.junit.Test

/** 图条、小图行、大图同时要一张图时只下载一次：后来的等前一个完，前一个取不回来就一起失败 */
class OneAtATimeTest {
    @Test
    fun `同一张排队，不同的不等`() = runTest {
        val turns = OneAtATime()
        val gate = CompletableDeferred<Unit>()
        val log = mutableListOf<String>()

        launch { turns.run("a") { log += "a1 开始"; gate.await(); log += "a1 完" } }
        launch { turns.run("a") { log += "a2 开始" } }
        launch { turns.run("b") { log += "b 开始" } }
        runCurrent()
        assertEquals(listOf("a1 开始", "b 开始"), log)

        gate.complete(Unit)
        runCurrent()
        assertEquals(listOf("a1 开始", "b 开始", "a1 完", "a2 开始"), log)
    }

    @Test
    fun `前一个失败或取消了，后来的照常轮到`() = runTest {
        val turns = OneAtATime()
        val first = launch { turns.run("a") { CompletableDeferred<Unit>().await() } }
        var hasRun = false
        launch { turns.run("a") { hasRun = true } }
        runCurrent()
        assertEquals(false, hasRun)

        first.cancel()
        runCurrent()
        assertEquals(true, hasRun)
        assertEquals("失败", runCatching { turns.run("a") { error("失败") } }.exceptionOrNull()?.message)
        assertEquals("还能再来", 1, turns.run("a") { 1 })
    }

    @Test
    fun `取不回来：正在排队的几处共用这一次失败，只请求一遍`() = runTest {
        val turns = OneAtATime()
        val gate = CompletableDeferred<Unit>()
        val log = mutableListOf<String>()

        listOf("图条", "小图行", "大图").forEach { place ->
            launch {
                val result = runCatching {
                    turns.run("a") {
                        log += "$place 请求"
                        gate.await()
                        error("连不上")
                    }
                }
                log += "$place ${result.exceptionOrNull()?.message}"
            }
        }
        runCurrent()
        gate.complete(Unit)
        runCurrent()

        assertEquals(listOf("图条 请求", "图条 连不上", "小图行 连不上", "大图 连不上"), log)
    }

    @Test
    fun `前一个滑走了：下一个自己去取，它取不回来时后面的才跟着失败`() = runTest {
        val turns = OneAtATime()
        val gate = CompletableDeferred<Unit>()
        val log = mutableListOf<String>()

        val gone = launch { turns.run("a") { CompletableDeferred<Unit>().await() } }
        launch {
            val result = runCatching {
                turns.run("a") {
                    log += "第二处请求"
                    gate.await()
                    error("连不上")
                }
            }
            log += "第二处${result.exceptionOrNull()?.message}"
        }
        launch {
            val result = runCatching { turns.run("a") { log += "第三处请求" } }
            log += "第三处${result.exceptionOrNull()?.message}"
        }
        runCurrent()
        assertEquals(emptyList<String>(), log)

        gone.cancel()
        runCurrent()
        assertEquals(listOf("第二处请求"), log)

        gate.complete(Unit)
        runCurrent()
        assertEquals(listOf("第二处请求", "第二处连不上", "第三处连不上"), log)
    }

    @Test
    fun `失败以后点重试是新的一次：排在前面的还没散，也重新请求`() = runTest {
        val turns = OneAtATime()
        val gate = CompletableDeferred<Unit>()
        val log = mutableListOf<String>()

        launch {
            runCatching { turns.run("a") { gate.await(); error("连不上") } }
            // 这时下面那处还排着，两次落在同一轮里
            log += turns.run("a") { "重试取到了" }
        }
        launch {
            log += runCatching { turns.run("a") { "自己又请求了" } }.exceptionOrNull()?.message ?: "没有失败"
        }
        runCurrent()
        gate.complete(Unit)
        runCurrent()

        assertEquals(listOf("连不上", "重试取到了"), log)
    }

    @Test
    fun `没取回来才共用；取回来了但不能当图看的，各自判断`() {
        val notFound = Response.Builder()
            .request(Request.Builder().url("https://example.com/a.png").build())
            .protocol(Protocol.HTTP_1_1)
            .code(404)
            .message("Not Found")
            .build()
        assertEquals("超时", true, isUnreachable(SocketTimeoutException()))
        assertEquals("服务器回了错误码", true, isUnreachable(HttpException(notFound)))
        assertEquals("徽章", false, isUnreachable(NotPictureException(20, 20)))
        assertEquals("解不开", false, isUnreachable(IllegalStateException()))
    }
}
