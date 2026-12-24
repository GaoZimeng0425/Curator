package dev.curator.reader.ui

import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import kotlinx.coroutines.Job
import kotlinx.coroutines.cancelAndJoin
import kotlinx.coroutines.delay
import android.app.Application
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import dev.curator.reader.ReaderApplication
import dev.curator.reader.data.ConnectionPayload
import dev.curator.reader.data.ItemDetail
import dev.curator.reader.data.ItemsResponse
import dev.curator.reader.data.ItemSummary
import dev.curator.reader.data.LibraryError
import dev.curator.reader.data.LibraryRepository
import dev.curator.reader.data.Pagination
import dev.curator.reader.data.PairedRoute
import dev.curator.reader.data.PairingInput
import dev.curator.reader.data.SidebarResponse
import dev.curator.reader.data.ThemeMode
import dev.curator.reader.data.ThemeStore
import dev.curator.reader.data.TreeNode
import java.util.UUID
import kotlinx.coroutines.launch

/**
 * 全局状态（FR2/FR4/FR7/FR8）：连接、树、侧栏、列表分页（含浏览维度过滤）、
 * 详情、搜索的唯一事实源。写路径仅 capture（分享面板 / 来源详情页的「收藏」）/move（详情页）两入口。
 */

sealed interface TreeState {
    data object Loading : TreeState
    data class Ready(val nodes: List<TreeNode>) : TreeState
    data class Failed(val error: LibraryError) : TreeState
}

/** 侧栏态（修订 13：抽屉与 Mac 侧栏同构）：GET /api/v1/sidebar 的结构——scopes 行 + 目录组 + 标签组 */
sealed interface SidebarState {
    data object Loading : SidebarState
    data class Ready(val sidebar: SidebarResponse) : SidebarState
    data class Failed(val error: LibraryError) : SidebarState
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

/**
 * 浏览维度（FR4.2/FR4.3 · 261122-android-share-capture 增补批）：目录/标签/星标/状态互斥，
 * 切换即重拉第一页——列表态的唯一事实源（替代裸 currentDir）。
 * Directory(null) = 「全部」（既有默认）、Directory("_inbox") = 「待整理」（侧栏 inbox 行）；
 * Tag/Starred/Status 为全库过滤（dir 不叠加）。
 * 修订 14：来源不再是库过滤维度——抽屉的「B 站」「Dia」进来源列表页（ui/source，读 Mac 上保存下来的清单），
 * 原来的 BrowseFilter.Source / items?source= 已撤。
 */
sealed interface BrowseFilter {
    data class Directory(val dir: String?) : BrowseFilter
    data class Tag(val tag: String) : BrowseFilter
    data object Starred : BrowseFilter
    data class Status(val raw: String) : BrowseFilter
}

/** 状态四段的展示名（与服务端 ItemStatus 四值枚举对齐，DetailScreen 同文案口径） */
fun statusTitleOf(raw: String): String = when (raw) {
    "wants" -> "想试"
    "tried" -> "已装"
    "using" -> "在用"
    "abandoned" -> "放弃"
    else -> raw
}

/** 过滤态标题（FR4.3）：列表 ScreenHeader 显示——#标签名 / ★ 星标 / 状态名 / 目录名|全部|待整理 */
val BrowseFilter.title: String
    get() = when (this) {
        is BrowseFilter.Directory -> when (dir) {
            null -> "全部"
            "_inbox" -> "待整理"
            else -> dir
        }
        is BrowseFilter.Tag -> "#$tag"
        BrowseFilter.Starred -> "★ 星标"
        is BrowseFilter.Status -> statusTitleOf(raw)
    }

/** 网络恢复后的重取间隔（累计约 2、5、10、20、40、60 秒）：等 Tailscale 重新连通 */
private val RECONNECT_BACKOFF_MS = listOf(2_000L, 3_000L, 5_000L, 10_000L, 20_000L, 20_000L)

class AppViewModel(app: Application) : AndroidViewModel(app) {
    private val store = (app as ReaderApplication).connectionStore
    private val themeStore = (app as ReaderApplication).themeStore

    // ---- 连接（FR7.1）----

    var connection by mutableStateOf<ConnectionPayload?>(null)
        private set
    var connecting by mutableStateOf(false)
        private set
    var connectError by mutableStateOf<String?>(null)
        private set

    // 修订 14：来源列表页（ui/source 的 SourceViewModel）共用这一个仓库实例——只读来源清单 + 详情页单条收藏
    internal var repository: LibraryRepository? = null
        private set

    /**
     * 连着的这一段；null = 没连接。换没换资料库看它，不看 [connection]：
     * 仓库没换、只有地址变了的时候，不该把人踢回列表。
     */
    var session by mutableStateOf<LibrarySession?>(null)
        private set
    private var connectJob: Job? = null

    // ---- 树（FR2.1）----

    var treeState by mutableStateOf<TreeState>(TreeState.Loading)
        private set

    // ---- 侧栏（修订 13：抽屉数据源，与 Mac 侧栏同构）----

    var sidebarState by mutableStateOf<SidebarState>(SidebarState.Loading)
        private set

    // ---- 列表（FR2.1/FR4.1；FR4.2 浏览维度）----

    /** 列表态唯一事实源：目录/标签/星标/状态四维互斥（BrowseFilter） */
    var filter by mutableStateOf<BrowseFilter>(BrowseFilter.Directory(null))
        private set

    var listState by mutableStateOf<ListState>(ListState.Loading)
        private set

    /** 下拉刷新进行中（FR5.3）：刷新不清列表（区别于首屏 Loading） */
    var refreshing by mutableStateOf(false)
        private set

    // ---- 详情（FR2.2/FR5.1/FR6.1）----

    var detailState by mutableStateOf<DetailState>(DetailState.None)
        private set
    var selectedId by mutableStateOf<String?>(null)
        private set

    // ---- 搜索（FR3.1）----

    var searchState by mutableStateOf(SearchState())
        private set

    // ---- 主题（DESIGN-MOBILE v1.2 修订 4）----

    /** 主题模式：MainActivity 的 ReaderTheme 读取即全 UI recompose；setTheme 落 DataStore */
    var themeMode by mutableStateOf(ThemeMode.System)
        private set

    // ---- 断连后自动重试（2026-12-01 用户：「断网, 显示无法连接, 关闭打开网络, 再打开app,依然显示无法连接」）----
    // 失败一次后此前只能手点「重试」：「再打开 App」只是把原进程切回前台、界面停在失败态；网络刚恢复时 Tailscale
    // 还要几秒才通，这时点开也会失败。现在：网络恢复（系统默认网络变为可用）或 App 回到前台，都把失败的部分重取一次。

    /** 来源页 / Wiki 等各自持有加载态的 ViewModel 在这里登记自己的「失败就重取」 */
    private val reconnectListeners = mutableSetOf<() -> Unit>()

    internal fun addReconnectListener(listener: () -> Unit) {
        reconnectListeners += listener
    }

    internal fun removeReconnectListener(listener: () -> Unit) {
        reconnectListeners -= listener
    }

    /** 把失败的部分重取一次；没失败的不动（不打断正在看的内容） */
    fun retryFailed() {
        if (repository == null) return
        if (treeState is TreeState.Failed) loadTree()
        if (sidebarState is SidebarState.Failed) loadSidebar()
        if (listState is ListState.Failed) reloadList()
        if (detailState is DetailState.Failed) retryDetail()
        reconnectListeners.toList().forEach { it() }
    }

    private val connectivity = app.getSystemService(ConnectivityManager::class.java)

    // 监听物理网络（Wi‑Fi / 移动数据，默认请求即 NOT_VPN）：Tailscale 常开时「默认网络」一直是那个 VPN，
    // 断开 Wi‑Fi 再连上它也不变，只听默认网络收不到「恢复了」（2026-12-01 真机实测）
    private var reconnectJob: Job? = null

    private val networkCallback = object : ConnectivityManager.NetworkCallback() {
        override fun onAvailable(network: Network) {
            // Wi‑Fi 回来后 Tailscale 要半分钟到一分钟才重新连通（2026-12-01 Pad 真机实测）：按退避间隔反复重取，
            // 直到不再有失败的部分；retryFailed 只动失败的部分，已经好了的不会被重拉
            reconnectJob?.cancel()
            reconnectJob = viewModelScope.launch {
                // 从家里的 Wi‑Fi 换到外面，原来的地址多半连不上了
                repository?.recheck()
                for (wait in RECONNECT_BACKOFF_MS) {
                    delay(wait)
                    if (!hasFailure()) break
                    retryFailed()
                }
            }
        }
    }

    /** 此刻有没有失败的部分（库这边；来源 / Wiki 的失败由它们自己的重取处理） */
    private fun hasFailure(): Boolean =
        treeState is TreeState.Failed || sidebarState is SidebarState.Failed ||
            listState is ListState.Failed || detailState is DetailState.Failed

    override fun onCleared() {
        runCatching { connectivity?.unregisterNetworkCallback(networkCallback) }
        session?.close()
        super.onCleared()
    }

    init {
        runCatching {
            connectivity?.registerNetworkCallback(
                NetworkRequest.Builder().addCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET).build(),
                networkCallback,
            )
        }
        viewModelScope.launch {
            themeMode = themeStore.current()
        }
        viewModelScope.launch {
            val saved = store.current()
            if (saved != null) {
                connection = saved
                repository = LibraryRepository(PairedRoute(saved, onMoved = ::connectionMoved))
                openLibrary()
            }
        }
    }

    // ---- 连接动作 ----

    /** 扫码与手动粘贴同径：解析 → 试连（GET tree）→ 成功才保存（FR7.1）。已经连着时没成功，原来的连接不动。 */
    fun saveFromPayload(raw: String) {
        connectJob = viewModelScope.launch {
            connecting = true
            connectError = null
            val payload = when (val input = ConnectionPayload.read(raw)) {
                is PairingInput.Ready -> input.payload
                is PairingInput.ForeignHost -> return@launch failConnecting(
                    // FR6.2 明文收紧：只连私网
                    "仅允许 Tailscale、飞连或局域网里的地址——收到：${input.host}",
                )
                PairingInput.NewerVersion -> return@launch failConnecting("Mac 端的 Curator 比手机 App 新，请更新手机 App")
                PairingInput.Unreadable -> return@launch failConnecting("内容不是有效的 Curator 配对信息——请重扫或手动检查")
            }
            val route = PairedRoute(payload, onMoved = ::connectionMoved)
            val probe = LibraryRepository(route)
            probe.tree().fold(
                onSuccess = {
                    store.save(route.payload)
                    connection = route.payload
                    repository = probe
                    connecting = false
                    openLibrary(sessionId = UUID.randomUUID().toString())
                },
                onFailure = { error -> failConnecting(error.message) },
            )
        }
    }

    private fun failConnecting(reason: String?) {
        connecting = false
        connectError = reason
    }

    /** 同一份配对换到了另一个地址：图片网址跟着换，存下来下次先试它 */
    private suspend fun connectionMoved(payload: ConnectionPayload) {
        if (!payload.isSamePairing(connection)) return
        connection = payload
        store.saveMove(payload)
    }

    fun resetConnection() {
        viewModelScope.launch {
            // 还在试连的不要了：断开以后它不能再连上，失败原因也不能冒到连接页
            connectJob?.cancelAndJoin()
            store.clear()
            closeLibrary()
            repository = null
            connection = null
            connecting = false
            connectError = null
        }
    }

    fun clearConnectError() {
        connectError = null
    }

    /** 设置屏三选一（v1.2 修订 4）：状态先落内存即时生效，再持久化 */
    fun setTheme(mode: ThemeMode) {
        themeMode = mode
        viewModelScope.launch { themeStore.set(mode) }
    }

    // ---- 库浏览动作 ----

    /**
     * 用 [repository] 开始新的一段，从「全部」列表看起。
     * 启动时读到的那次 id 固定：进程被系统回收后回来，界面状态还对得上。
     */
    private fun openLibrary(sessionId: String = "saved") {
        closeLibrary()
        session = LibrarySession(sessionId, viewModelScope)
        loadSidebar()
        // 目录树仍单独现读：详情页「移动到…」的目录选择（ui/detail）读的是 treeState，与抽屉数据源分开
        loadTree()
        reloadList()
    }

    /** 离开现在这个资料库：没回来的请求作废，看过的内容全部回到初始 */
    private fun closeLibrary() {
        session?.close()
        session = null
        treeState = TreeState.Loading
        sidebarState = SidebarState.Loading
        filter = BrowseFilter.Directory(null)
        refreshing = false
        listState = ListState.Loading
        detailState = DetailState.None
        selectedId = null
        searchState = SearchState()
        moving = false
        moveError = null
    }

    fun loadTree() {
        val repo = repository ?: return
        treeState = TreeState.Loading
        session?.launch {
            repo.tree().fold(
                onSuccess = { treeState = TreeState.Ready(it.nodes) },
                onFailure = { treeState = TreeState.Failed(it as? LibraryError ?: LibraryError.Unreachable(it)) },
            )
        }
    }

    /**
     * 侧栏结构（修订 13）：现读 sidebar 端点，失败不阻断浏览（抽屉段就地提示，不静默）。
     * 修订 14：来源详情页收藏成功后也调一次——抽屉里「待整理」与来源的计数要跟上。
     */
    fun loadSidebar() {
        val repo = repository ?: return
        sidebarState = SidebarState.Loading
        session?.launch {
            repo.sidebar().fold(
                onSuccess = { sidebarState = SidebarState.Ready(it) },
                onFailure = { sidebarState = SidebarState.Failed(it as? LibraryError ?: LibraryError.Unreachable(it)) },
            )
        }
    }

    // ---- 浏览维度动作（FR4.2/FR4.3）----

    fun selectDirectory(dir: String?) {
        filter = BrowseFilter.Directory(dir)
        reloadList()
    }

    fun selectTag(tag: String) {
        filter = BrowseFilter.Tag(tag)
        reloadList()
    }

    fun selectStarred() {
        filter = BrowseFilter.Starred
        reloadList()
    }

    fun selectStatus(raw: String) {
        filter = BrowseFilter.Status(raw)
        reloadList()
    }

    // 修订 14：抽屉的「B 站」「Dia」不再走这里——LibraryScreen 的来源行直接导航到来源列表页（ui/source）

    /** 一键清除（FR4.3）：回到「全部」 */
    fun clearFilter() {
        selectDirectory(null)
    }

    /** 当前过滤维度 → items 查询参数（互斥维度逐态映射；Directory 之外的维度全库过滤） */
    private suspend fun fetchPage(repo: LibraryRepository, page: Int): Result<ItemsResponse> =
        when (val f = filter) {
            is BrowseFilter.Directory -> repo.items(dir = f.dir, page = page)
            is BrowseFilter.Tag -> repo.items(dir = null, page = page, tag = f.tag)
            BrowseFilter.Starred -> repo.items(dir = null, page = page, starred = true)
            is BrowseFilter.Status -> repo.items(dir = null, page = page, status = f.raw)
        }

    private fun reloadList() {
        val repo = repository ?: return
        listState = ListState.Loading
        session?.launch {
            fetchPage(repo, page = 1).fold(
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

    /** 下拉刷新（FR5.3 · 增补批）：当前目录/过滤态重拉第一页——不清列表（刷新中可见旧内容），
     *  失败保留现列表不打断浏览；过滤维度切换竞态以请求时快照比对丢弃过期响应。 */
    fun refresh() {
        val repo = repository ?: return
        if (refreshing) return
        refreshing = true
        val requestFilter = filter
        session?.launch {
            fetchPage(repo, page = 1).fold(
                onSuccess = { response ->
                    refreshing = false
                    if (filter == requestFilter) {
                        listState = ListState.Ready(
                            items = response.items,
                            page = response.page.page,
                            totalPages = response.page.totalPages,
                            loadingMore = false,
                        )
                    }
                },
                onFailure = { refreshing = false },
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
        session?.launch {
            val nextPage = Pagination.nextPage(ready.page)
            fetchPage(repo, page = nextPage).fold(
                onSuccess = { response ->
                    val current = listState as? ListState.Ready ?: return@fold
                    // 过滤/目录切换竞态保护：页码不连贯即丢弃本批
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
        session?.launch {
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
        session?.launch {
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
        session?.launch {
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

    // ---- 移动动作（FR3.1 · 261122-android-share-capture：详情页「移动到…」）----

    var moving by mutableStateOf(false)
        private set
    var moveError by mutableStateOf<LibraryError?>(null)
        private set

    /**
     * 移动条目到指定目录（destDir 相对资料库根；服务端建目录/拒 `..`，语义与 Mac 端
     * MCP move 一致）。成功后经既有状态流即时更新——详情重取、列表、目录树与侧栏重载，
     * 同源内存投影、无轮询（FR3.1）。
     */
    fun moveTo(id: String, destDir: String) {
        val repo = repository ?: return
        moving = true
        moveError = null
        session?.launch {
            repo.moveTo(id, destDir).fold(
                onSuccess = {
                    moving = false
                    openItem(id)
                    reloadList()
                    loadTree()
                    loadSidebar()
                },
                onFailure = { error ->
                    moving = false
                    moveError = error as? LibraryError ?: LibraryError.Unreachable(error)
                },
            )
        }
    }

    fun clearMoveError() {
        moveError = null
    }
}
