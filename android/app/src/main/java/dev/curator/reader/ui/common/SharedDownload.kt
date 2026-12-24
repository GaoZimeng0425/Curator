package dev.curator.reader.ui.common

import coil.intercept.Interceptor
import coil.request.ImageResult
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock

/** 同一个 key 的活一件一件做，不同 key 的互不等 */
class OneAtATime {
    private class Turn {
        val mutex = Mutex()
        var users = 0
    }

    private val turns = HashMap<String, Turn>()

    suspend fun <T> run(key: String, block: suspend () -> T): T {
        val turn = synchronized(turns) { turns.getOrPut(key, ::Turn).also { it.users++ } }
        try {
            return turn.mutex.withLock { block() }
        } finally {
            synchronized(turns) { if (--turn.users == 0) turns.remove(key) }
        }
    }
}

/** 图条、正文小图、大图会同时要同一张图：后来的等前一个下完，直接用磁盘缓存，不重复下载 */
class SharedDownload : Interceptor {
    private val turns = OneAtATime()

    override suspend fun intercept(chain: Interceptor.Chain): ImageResult =
        turns.run(chain.request.data.toString()) { chain.proceed(chain.request) }
}
