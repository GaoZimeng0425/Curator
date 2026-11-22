package dev.curator.reader

import android.app.Application
import dev.curator.reader.data.ConnectionStore

/**
 * 应用入口：持有连接存储单例（VM 经 AndroidViewModel 取用）。
 */
class ReaderApplication : Application() {
    lateinit var connectionStore: ConnectionStore
        private set

    override fun onCreate() {
        super.onCreate()
        connectionStore = ConnectionStore(this)
    }
}
