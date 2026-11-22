package dev.curator.reader.ui

import android.app.Application
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import dev.curator.reader.ReaderApplication
import dev.curator.reader.data.ApiFactory
import dev.curator.reader.data.ConnectionPayload
import dev.curator.reader.data.ItemDetail
import dev.curator.reader.data.ItemSummary
import dev.curator.reader.data.LibraryError
import dev.curator.reader.data.LibraryRepository
import dev.curator.reader.data.Pagination
import dev.curator.reader.data.TreeNode
import kotlinx.coroutines.launch

/**
 * 全局状态（FR2/FR7/FR8）：连接、树、列表分页、详情、搜索的唯一事实源。
 * 只读客户端无写路径——所有状态都由「读取 + 错误折叠」构成。
 */

sealed interface TreeState {
    data object Loading : TreeState
    data class Ready(val nodes: List<TreeNode>) : TreeState
    data class Failed(val error: LibraryError) : TreeState
}

sealed interface ListState {
    data object Loading : ListState
    data class Ready(
        val items: List<ItemSummary>,
        val page: Int,
        val totalPages: Int,
        val loadingMore: Boolean,
    ) : ListState

    data class Failed(val error: LibraryError) : ListState
}

sealed interface DetailState {
    /** 未选中（pad 双栏的空右栏） */
    data object None : DetailState
    data object Loading : DetailState
    data class Ready(val detail: ItemDetail, val viewingOriginal: Boolean) : DetailState
    data class Failed(val error: LibraryError) : DetailState
}

data class SearchState(
    val submittedQuery: String? = null,
    val loading: Boolean = false,
    val results: List<ItemSummary> = emptyList(),
    val page: Int = 0,
    val totalPages: Int = 0,
    val loadingMore: Boolean = false,
    val error: LibraryError? = null,
)

class AppViewModel(app: Application) : AndroidViewModel(app) {
    private val store = (app as ReaderApplication).connectionStore

    // ---- 连接（FR7.1）----

    var connection by mutableStateOf<ConnectionPayload?>(null)
        private set
    var connecting by mutableStateOf(false)
        private set
    var connectError by mutableStateOf<String?>(null)
        private set

    private var repository: LibraryRepository? = null

    // ---- 树（FR2.1）----

    var treeState by mutableStateOf<TreeState>(TreeState.Loading)
        private set
    var currentDir by mutableStateOf<String?>(null)
        private set

    // ---- 列表（FR2.1/FR4.1）----

    var listState by mutableStateOf<ListState>(ListState.Loading)
        private set

    // ---- 详情（FR2.2/FR5.1/FR6.1）----

    var detailState by mutableStateOf<DetailState>(DetailState.None)
        private set
    var selectedId by mutableStateOf<String?>(null)
        private set

    // ---- 搜索（FR3.1）----

    var searchState by mutableStateOf(SearchState())
        private set

    init {
        viewModelScope.launch {
            val saved = store.current()
            if (saved != null) {
                connection = saved
                repository = LibraryRepository(ApiFactory.create(saved))
                openLibrary()
            }
        }
    }

    // ---- 连接动作 ----

    /** 扫码与手动粘贴同径：解析 → 试连（GET tree）→ 成功才保存（FR7.1）。 */
    fun saveFromPayload(raw: String) {
        viewModelScope.launch {
            connecting = true
            connectError = null
            val payload = ConnectionPayload.parse(raw)
            if (payload == null) {
                connecting = false
                connectError = "内容不是有效的 Curator 配对信息——请重扫或手动检查"
                return@launch
            }
            val probe = LibraryRepository(ApiFactory.create(payload))
            probe.tree().fold(
                onSuccess = {
                    store.save(payload)
                    connection = payload
                    repository = probe
                    connecting = false
                    openLibrary()
                },
                onFailure = { error ->
                    connecting = false
                    connectError = error.message
                },
            )
        }
    }

    fun resetConnection() {
        viewModelScope.launch {
            store.clear()
            repository = null
            connection = null
            connectError = null
            treeState = TreeState.Loading
            listState = ListState.Loading
            detailState = DetailState.None
            selectedId = null
            searchState = SearchState()
        }
    }

    fun clearConnectError() {
        connectError = null
    }

    // ---- 库浏览动作 ----

    private fun openLibrary() {
        loadTree()
        reloadList()
    }

    fun loadTree() {
        val repo = repository ?: return
        treeState = TreeState.Loading
        viewModelScope.launch {
            repo.tree().fold(
                onSuccess = { treeState = TreeState.Ready(it.nodes) },
                onFailure = { treeState = TreeState.Failed(it as? LibraryError ?: LibraryError.Unreachable(it)) },
            )
        }
    }

    fun selectDirectory(dir: String?) {
        currentDir = dir
        reloadList()
    }

    private fun reloadList() {
        val repo = repository ?: return
        listState = ListState.Loading
        viewModelScope.launch {
            repo.items(dir = currentDir, page = 1).fold(
                onSuccess = { response ->
                    listState = ListState.Ready(
                        items = response.items,
                        page = response.page.page,
                        totalPages = response.page.totalPages,
                        loadingMore = false,
                    )
                },
                onFailure = { listState = ListState.Failed(it as? LibraryError ?: LibraryError.Unreachable(it)) },
            )
        }
    }

    fun retryList() {
        when (listState) {
            is ListState.Failed -> reloadList()
            else -> {}
        }
    }

    /** 滚动到底自动取下一页（FR2.1 分页口径） */
    fun loadNextPage() {
        val repo = repository ?: return
        val ready = listState as? ListState.Ready ?: return
        if (ready.loadingMore || !Pagination.hasMore(ready.page, ready.totalPages)) return
        listState = ready.copy(loadingMore = true)
        viewModelScope.launch {
            val nextPage = Pagination.nextPage(ready.page)
            repo.items(dir = currentDir, page = nextPage).fold(
                onSuccess = { response ->
                    val current = listState as? ListState.Ready ?: return@fold
                    // 目录切换竞态保护：页码不连贯即丢弃本批
                    if (response.page.page == Pagination.nextPage(current.page)) {
                        listState = current.copy(
                            items = current.items + response.items,
                            page = response.page.page,
                            totalPages = response.page.totalPages,
                            loadingMore = false,
                        )
                    }
                },
                onFailure = {
                    val current = listState as? ListState.Ready ?: return@fold
                    listState = current.copy(loadingMore = false)
                },
            )
        }
    }

    // ---- 详情动作 ----

    fun openItem(id: String) {
        val repo = repository ?: return
        selectedId = id
        detailState = DetailState.Loading
        viewModelScope.launch {
            repo.item(id).fold(
                onSuccess = { detailState = DetailState.Ready(it, viewingOriginal = false) },
                onFailure = { detailState = DetailState.Failed(it as? LibraryError ?: LibraryError.Unreachable(it)) },
            )
        }
    }

    fun closeDetail() {
        selectedId = null
        detailState = DetailState.None
    }

    fun retryDetail() {
        val id = selectedId ?: return
        openItem(id)
    }

    /** 「正文 | 原文」切换（FR6.1） */
    fun toggleOriginal() {
        val ready = detailState as? DetailState.Ready ?: return
        detailState = ready.copy(viewingOriginal = !ready.viewingOriginal)
    }

    // ---- 搜索动作（FR3.1：Mac 端执行，权重语义与 Mac 一致）----

    fun submitSearch(query: String) {
        val repo = repository ?: return
        val trimmed = query.trim()
        if (trimmed.isEmpty()) return
        searchState = SearchState(submittedQuery = trimmed, loading = true)
        viewModelScope.launch {
            repo.search(trimmed, page = 1).fold(
                onSuccess = { response ->
                    searchState = searchState.copy(
                        loading = false,
                        results = response.items,
                        page = response.page.page,
                        totalPages = response.page.totalPages,
                    )
                },
                onFailure = { error ->
                    searchState = searchState.copy(loading = false, error = error as? LibraryError ?: LibraryError.Unreachable(error)) },
            )
        }
    }

    fun loadNextSearchPage() {
        val repo = repository ?: return
        val state = searchState
        val query = state.submittedQuery ?: return
        if (state.loadingMore || state.loading) return
        if (!Pagination.hasMore(state.page, state.totalPages)) return
        searchState = state.copy(loadingMore = true)
        viewModelScope.launch {
            repo.search(query, page = Pagination.nextPage(state.page)).fold(
                onSuccess = { response ->
                    searchState = searchState.copy(
                        loadingMore = false,
                        results = searchState.results + response.items,
                        page = response.page.page,
                        totalPages = response.page.totalPages,
                    )
                },
                onFailure = { searchState = searchState.copy(loadingMore = false) },
            )
        }
    }

    fun clearSearch() {
        searchState = SearchState()
    }
}
