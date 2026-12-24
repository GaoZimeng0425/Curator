package dev.curator.reader.ui.common

import java.io.IOException
import java.util.concurrent.CountDownLatch
import java.util.concurrent.atomic.AtomicInteger
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Test

/** 画图的时限：到点不等，同一张超时过就不再画 */
class TimeBoxedTest {
    private val boxed = TimeBoxed("test-draw", limitMs = 200, stackBytes = 1L shl 20)

    @Test(timeout = 10_000)
    fun `超时过一次就记住，不再起线程；别的照常`() = runBlocking {
        val runs = AtomicInteger()
        val never = CountDownLatch(1)
        val stuck = {
            runs.incrementAndGet()
            // 装作不理会中断的画图代码
            while (never.count > 0) runCatching { never.await() }
        }
        repeat(3) { assertThrows(TooSlowException::class.java) { runBlocking { boxed.run("慢图", stuck) } } }
        assertEquals("只画过一次", 1, runs.get())
        assertEquals("别的图", 7, boxed.run("快图") { 7 })
        never.countDown()
    }

    @Test(timeout = 10_000)
    fun `里面抛的异常原样出来，下次照常再做`() = runBlocking {
        val error = assertThrows(IOException::class.java) { runBlocking { boxed.run("图") { throw IOException("坏了") } } }
        assertEquals("坏了", error.message)
        assertEquals(1, boxed.run("图") { 1 })
    }
}
