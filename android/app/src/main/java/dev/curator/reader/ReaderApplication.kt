package dev.curator.reader

import android.app.Application
import coil.ImageLoader
import coil.ImageLoaderFactory
import dev.curator.reader.data.ConnectionStore
import dev.curator.reader.data.ThemeStore
import dev.curator.reader.ui.common.SharedDownload
import dev.curator.reader.ui.common.SvgPictures

/**
 * 应用入口：持有连接/主题存储单例（VM 经 AndroidViewModel 取用）。
 */
class ReaderApplication : Application(), ImageLoaderFactory {
    lateinit var connectionStore: ConnectionStore
        private set

    /** v1.2 修订 4：主题偏好（DataStore），Main/Share 两入口共用同一份。 */
    lateinit var themeStore: ThemeStore
        private set

    override fun onCreate() {
        super.onCreate()
        connectionStore = ConnectionStore(this)
        themeStore = ThemeStore(this)
    }

    override fun newImageLoader(): ImageLoader =
        ImageLoader.Builder(this).components {
            add(SharedDownload())
            add(SvgPictures)
        }.build()
}
