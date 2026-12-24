package dev.curator.reader.ui

import androidx.lifecycle.ViewModelStore
import androidx.lifecycle.ViewModelStoreOwner
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.job
import kotlinx.coroutines.launch

/**
 * 连着一台 Mac 的这一段：从配对成功（或启动时读到保存的连接）到断开，或换成另一份配对。
 * 只属于这个资料库的东西都挂在它上面：没回来的请求、来源页 / Wiki / 看图的 ViewModel、
 * 界面状态（ReaderApp 按 [id] 分开）。[close] 一次全清，旧的写不进新资料库。
 */
class LibrarySession(
    /** 界面状态按它分开存；不同的两段不能重复 */
    val id: String,
    parent: CoroutineScope,
) : ViewModelStoreOwner {
    private val scope = CoroutineScope(parent.coroutineContext + SupervisorJob(parent.coroutineContext.job))

    override val viewModelStore = ViewModelStore()

    /** 向这个资料库要东西都从这里发：[close] 之后回来的结果直接丢掉 */
    fun launch(block: suspend CoroutineScope.() -> Unit): Job = scope.launch(block = block)

    fun close() {
        scope.coroutineContext.job.cancel()
        viewModelStore.clear()
    }
}
