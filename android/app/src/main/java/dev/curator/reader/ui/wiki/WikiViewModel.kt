package dev.curator.reader.ui.wiki

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.ViewModel
import androidx.lifecycle.ViewModelProvider
import androidx.lifecycle.viewModelScope
import androidx.lifecycle.viewmodel.initializer
import androidx.lifecycle.viewmodel.viewModelFactory
import dev.curator.reader.data.LibraryError
import dev.curator.reader.data.LibraryRepository
import dev.curator.reader.data.WikiPageDto
import dev.curator.reader.data.WikiPageSummaryDto
import dev.curator.reader.ui.AppViewModel
import kotlinx.coroutines.launch

/**
 * Wiki（2026-12-01：Mac 能看的手机也要能看）：页列表 + 正在看的那一页。只读——页由 agent 在 Mac 那边写。
 */
class WikiViewModel(private val repo: LibraryRepository) : ViewModel() {
    var listState by mutableStateOf<WikiListState>(WikiListState.Loading)
        private set
    var pageState by mutableStateOf<WikiPageState>(WikiPageState.None)
        private set
    /** 正在看的页名；null = 没在看 */
    var openedSlug by mutableStateOf<String?>(null)
        private set

    init {
        reload()
    }

    fun reload() {
        listState = WikiListState.Loading
        viewModelScope.launch {
            listState = repo.wikiPages().fold(
                onSuccess = { WikiListState.Ready(it.pages) },
                onFailure = { WikiListState.Failed(it.toLibraryError()) },
            )
        }
    }

    /** 打开一页（同一页再点不重拉） */
    fun open(slug: String) {
        if (slug == openedSlug && pageState is WikiPageState.Ready) return
        openedSlug = slug
        loadPage(slug)
    }

    fun retryPage() {
        openedSlug?.let(::loadPage)
    }

    /** 断连恢复后：失败的列表 / 页重取一次 */
    fun retryIfFailed() {
        if (listState is WikiListState.Failed) reload()
        if (pageState is WikiPageState.Failed) retryPage()
    }

    /** 从 AppViewModel 注销自己（工厂里登记时设好） */
    internal var detach: (() -> Unit)? = null

    override fun onCleared() {
        detach?.invoke()
        super.onCleared()
    }

    fun close() {
        openedSlug = null
        pageState = WikiPageState.None
    }

    private fun loadPage(slug: String) {
        pageState = WikiPageState.Loading
        viewModelScope.launch {
            val result = repo.wikiPage(slug)
            // 请求期间又点了别的页：丢掉过期响应
            if (openedSlug != slug) return@launch
            pageState = result.fold(
                onSuccess = { WikiPageState.Ready(it) },
                onFailure = { WikiPageState.Failed(it.toLibraryError()) },
            )
        }
    }

    companion object {
        /** 仓库与库侧共用 AppViewModel 那一个；Wiki 只在已连接时可达 */
        fun factory(appVm: AppViewModel): ViewModelProvider.Factory = viewModelFactory {
            initializer {
                WikiViewModel(repo = checkNotNull(appVm.repository) { "Wiki 只在已连接 Curator 后可达" }).also { vm ->
                    val listener: () -> Unit = vm::retryIfFailed
                    appVm.addReconnectListener(listener)
                    vm.detach = { appVm.removeReconnectListener(listener) }
                }
            }
        }
    }
}

sealed interface WikiListState {
    data object Loading : WikiListState
    data class Ready(val pages: List<WikiPageSummaryDto>) : WikiListState
    data class Failed(val error: LibraryError) : WikiListState
}

sealed interface WikiPageState {
    data object None : WikiPageState
    data object Loading : WikiPageState
    data class Ready(val page: WikiPageDto) : WikiPageState
    data class Failed(val error: LibraryError) : WikiPageState
}

private fun Throwable.toLibraryError(): LibraryError = this as? LibraryError ?: LibraryError.Unreachable(this)

/** Wiki 页里的条目链接：curator-item://<8 位 id> → id；别的链接 null（照常交给系统打开） */
internal fun wikiItemIdOf(uri: String): String? {
    val prefix = "curator-item://"
    if (!uri.startsWith(prefix)) return null
    return uri.removePrefix(prefix).trimEnd('/').takeIf { Regex("[0-9a-f]{8}").matches(it) }
}
