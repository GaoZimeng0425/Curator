package dev.curator.reader.ui.common

import coil.intercept.Interceptor
import coil.network.HttpException
import coil.request.ErrorResult
import coil.request.ImageResult
import java.io.IOException
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock

/**
 * 同一个 key 的活一件一件做，不同 key 的互不等。
 * 一件失败（抛异常）时，正排着队的跟着一起失败，不各自再试一遍；失败之后才来的是新的一次，照常做。
 * 被取消不算失败，排着的下一个自己做。
 */
class OneAtATime {
    private class Turn {
        val mutex = Mutex()
        var users = 0
        var lastError: Exception? = null
    }

    private val turns = HashMap<String, Turn>()

    suspend fun <T> run(key: String, block: suspend () -> T): T {
        // 来的时候已经有的失败不算自己的，排队期间新出的才算
        val (turn, oldError) = synchronized(turns) {
            val turn = turns.getOrPut(key, ::Turn)
            turn.users++
            turn to turn.lastError
        }
        try {
            return turn.mutex.withLock {
                turn.lastError?.takeIf { it !== oldError }?.let { throw it }
                try {
                    block()
                } catch (e: CancellationException) {
                    throw e
                } catch (e: Exception) {
                    synchronized(turns) { turn.lastError = e }
                    throw e
                }
            }
        } finally {
            synchronized(turns) { if (--turn.users == 0) turns.remove(key) }
        }
    }
}

/** 图没取回来：连不上、超时、断在半路，或服务器回了错误码。取回来了但解不开、是徽章的不算 */
internal fun isUnreachable(error: Throwable): Boolean = error is IOException || error is HttpException

/**
 * 图条、正文小图、大图会同时要同一张图：后来的等前一个下完，直接用磁盘缓存，不重复下载；
 * 前一个没取回来，等着的几处一起失败，不各自再等一遍超时。
 */
class SharedDownload : Interceptor {
    private class Unreachable(val error: Throwable) : Exception(error)

    private val turns = OneAtATime()

    override suspend fun intercept(chain: Interceptor.Chain): ImageResult = try {
        turns.run(chain.request.data.toString()) {
            // Coil 的失败是返回值不是异常。解不开、是徽章的不共用：列表和详情的解码器不同，各自从磁盘缓存再判断
            val result = chain.proceed(chain.request)
            if (result is ErrorResult && isUnreachable(result.throwable)) throw Unreachable(result.throwable)
            result
        }
    } catch (e: Unreachable) {
        ErrorResult(chain.request.error, chain.request, e.error)
    }
}
