package dev.curator.reader.ui.common

import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.ExecutionException
import java.util.concurrent.FutureTask
import java.util.concurrent.TimeUnit
import java.util.concurrent.TimeoutException
import kotlinx.coroutines.runInterruptible

/** 到点还没做完，或者以前就没做完过 */
class TooSlowException(message: String) : Exception(message)

/**
 * 单独起一条线程做事，过了 [limitMs] 就不等了，报 [TooSlowException]，界面不会一直转圈。
 * 做事的代码不理会中断时那条线程停不下来，所以同一个 key 超时过一次就记住，之后直接报，不再起线程。
 */
internal class TimeBoxed(private val name: String, private val limitMs: Long, private val stackBytes: Long) {
    private val tooSlow = ConcurrentHashMap.newKeySet<Any>()

    suspend fun <T> run(key: Any, block: () -> T): T {
        if (key in tooSlow) throw TooSlowException("$name：上次就没做完")
        val task = FutureTask(block)
        Thread(null, task, name, stackBytes).apply { isDaemon = true }.start()
        return try {
            runInterruptible { task.await(key) }
        } finally {
            task.cancel(true)
        }
    }

    /** 异常在这里就拆开：出了 runInterruptible，协程库可能再包一层，拿不到原来那个 */
    private fun <T> FutureTask<T>.await(key: Any): T = try {
        get(limitMs, TimeUnit.MILLISECONDS)
    } catch (e: ExecutionException) {
        throw e.cause ?: e
    } catch (_: TimeoutException) {
        tooSlow += key
        throw TooSlowException("$name：$limitMs 毫秒还没做完")
    }
}
