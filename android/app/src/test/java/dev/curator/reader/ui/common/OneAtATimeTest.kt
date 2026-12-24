package dev.curator.reader.ui.common

import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Test

/** 图条、小图行、大图同时要一张图时只下载一次：后来的等前一个完 */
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
}
