package dev.curator.reader.ui.source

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
import dev.curator.reader.data.Pagination
import dev.curator.reader.data.ShareContentMapper
import dev.curator.reader.data.SourceEntry
import dev.curator.reader.data.SourceItemDto
import dev.curator.reader.data.SourceShelfDto
import dev.curator.reader.ui.AppViewModel
import kotlinx.coroutines.launch

/**
 * 来源目录（修订 14）的状态机：读 Mac 上「同步」保存下来的清单（GET /sources → GET /source-items），
 * 浏览形态 = 各清单（收藏夹）→ 条目列表 → 点开看详情。**只读**——这里唯一会往库里写的是 [capture]，
 * 而它只在用户于详情页亲手点「收藏」时调一次：绝不批量、绝不自动、没有「同步」（同步在 Mac 上做）。
 *
 * 一个来源页一个实例（NavHost 的 `source/{id}` 那一段持有），来源条目详情页经父路由共用同一个实例——
 * 收藏成功后「已在库」要同时落在列表那一行与详情页上，且不重拉列表。
 */
class SourceViewModel(
    private val repo: LibraryRepository,
    /** 来源 id：侧栏 scopes 里 `source:<raw>` 的 raw（如 bilibili / dia），即接口的 source 参数 */
    val sourceId: String,
    /** 收藏成功后的回调（库侧刷新抽屉计数——「待整理」与来源的数字要跟上） */
    private val onCaptured: () -> Unit = {},
) : ViewModel() {

    var catalog by mutableStateOf<SourceCatalogState>(SourceCatalogState.Loading)
        private set
    var listState by mutableStateOf<SourceListState>(SourceListState.Loading)
        private set
    /** 当前清单（收藏夹）的 id，原样；null = 这个来源还没有清单可列（没同步过） */
    var shelfId by mutableStateOf<String?>(null)
        private set
    /** 下拉刷新进行中：不清列表（区别于首屏 Loading） */
    var refreshing by mutableStateOf(false)
        private set
    /** 来源详情页正在看的那一条 */
    var selected by mutableStateOf<SourceItemDto?>(null)
        private set
    /**
     * 每条各记各的收藏状态：条目 id → 状态（2026-12-01：此前只记最近一条，A 还没收完就去收 B，
     * A 之后失败了也没有任何提示、列表里也不标——你会以为收上了）
     */
    var captures by mutableStateOf<Map<String, SourceCaptureState>>(emptyMap())
        private set

    /** 接口给的当前来源（标题 / 是否同步过 / 清单）；清单目录未就绪为 null */
    val source: SourceEntry?
        get() = (catalog as? SourceCatalogState.Ready)?.sources?.firstOrNull { it.id == sourceId }

    init {
        reload()
    }

    // ---- 清单目录与第一页 ----

    /** 首次进入与失败重试：清单目录 + 当前清单的第一页一起现读（首屏走骨架） */
    fun reload() {
        catalog = SourceCatalogState.Loading
        viewModelScope.launch {
            repo.sources().fold(
                onSuccess = { response ->
                    catalog = SourceCatalogState.Ready(response.sources)
                    // 上次的清单还在就留在原处（重试不跳夹），否则落第一个；没有清单 = 没同步过
                    val shelves = shelvesOf(response.sources)
                    shelfId = shelves.firstOrNull { it.id == shelfId }?.id ?: shelves.firstOrNull()?.id
                    loadFirstPage(shelfId, silent = false)
                },
                onFailure = { catalog = SourceCatalogState.Failed(it.toLibraryError()) },
            )
        }
    }

    /**
     * 下拉刷新：只刷当前清单的第一页——不切清单、不累积页；清单目录顺带现读（Mac 上同步过之后，
     * 新的清单才出得来、没同步过的来源也靠这一下重新看）。还是同一个清单且屏上有内容时静默刷
     * （刷新中可见旧内容，失败保留现内容不打断浏览）；换了清单 / 之前是空态就没有可保留的内容，
     * 照首屏走骨架与错误态。
     */
    fun refresh() {
        if (refreshing) return
        refreshing = true
        viewModelScope.launch {
            repo.sources().fold(
                onSuccess = { response ->
                    catalog = SourceCatalogState.Ready(response.sources)
                    val shelves = shelvesOf(response.sources)
                    val target = shelves.firstOrNull { it.id == shelfId }?.id ?: shelves.firstOrNull()?.id
                    val keepContent = target != null && target == shelfId &&
                        ((listState as? SourceListState.Ready)?.items?.orEmpty()?.isNotEmpty() == true)
                    shelfId = target
                    loadFirstPage(target, silent = keepContent)
                },
                onFailure = { refreshing = false },
            )
        }
    }

    /** 切换清单（收藏夹）：加载该夹第一页——切换即加载 */
    fun selectShelf(id: String) {
        if (id == shelfId) return
        shelfId = id
        loadFirstPage(id, silent = false)
    }

    /** 这个来源可列的清单：接口没给这个来源、或没同步过，就是没有 */
    private fun shelvesOf(sources: List<SourceEntry>): List<SourceShelfDto> {
        val entry = sources.firstOrNull { it.id == sourceId } ?: return emptyList()
        return if (entry.synced) entry.shelves else emptyList()
    }

    /** 清单第一页；silent = 下拉刷新（不出骨架、失败不进错误态）。请求期间切了夹即丢弃过期响应 */
    private fun loadFirstPage(shelf: String?, silent: Boolean) {
        if (!silent) listState = SourceListState.Loading
        viewModelScope.launch {
            if (shelf == null) {
                refreshing = false
                listState = SourceListState.Ready(emptyList(), page = 1, totalPages = 0, loadingMore = false)
                return@launch
            }
            repo.sourceItems(sourceId, shelf, page = 1).fold(
                onSuccess = { response ->
                    refreshing = false
                    if (shelfId == shelf) {
                        listState = SourceListState.Ready(
                            items = response.items,
                            page = response.page.page,
                            totalPages = response.page.totalPages,
                            loadingMore = false,
                        )
                    }
                },
                onFailure = { error ->
                    refreshing = false
                    if (!silent && shelfId == shelf) listState = SourceListState.Failed(error.toLibraryError())
                },
            )
        }
    }

    /** 滚动到底自动取下一页（分页口径同库列表 FR2.1）；切夹 / 刷新竞态以清单 id 与页码连贯性丢弃本批 */
    fun loadNextPage() {
        val ready = listState as? SourceListState.Ready ?: return
        if (ready.loadingMore || !Pagination.hasMore(ready.page, ready.totalPages)) return
        val shelf = shelfId ?: return
        listState = ready.copy(loadingMore = true)
        viewModelScope.launch {
            val nextPage = Pagination.nextPage(ready.page)
            repo.sourceItems(sourceId, shelf, page = nextPage).fold(
                onSuccess = { response ->
                    val current = listState as? SourceListState.Ready ?: return@fold
                    if (shelfId == shelf && response.page.page == Pagination.nextPage(current.page)) {
                        listState = current.copy(
                            items = current.items + response.items,
                            page = response.page.page,
                            totalPages = response.page.totalPages,
                            loadingMore = false,
                        )
                    }
                },
                onFailure = {
                    val current = listState as? SourceListState.Ready ?: return@fold
                    if (shelfId == shelf && current.loadingMore) listState = current.copy(loadingMore = false)
                },
            )
        }
    }

    // ---- 详情与单条收藏 ----

    /** 点开一条看详情；做成了的结果不带到这一次（列表行已标已在库），失败的留着——看得到、能重试 */
    fun open(item: SourceItemDto) {
        selected = item
        captures = CaptureLedger.reopened(captures, item.id)
    }

    /** 这一条的收藏状态；没收过就是 Idle */
    fun captureStateOf(item: SourceItemDto): SourceCaptureState = CaptureLedger.stateOf(captures, item.id)

    /**
     * 收藏这一条——**用户在详情页亲手点「收藏」才调**（绝不批量、绝不自动）。
     * 走与分享收录同一个 POST /capture（载荷见 [ShareContentMapper.mapSourceItem]）。
     * 成功只改这一条：标成已在库、记下库里那条的 id（服务端给了才有），不重拉列表；
     * existing = 判重命中（本来就在库里），按成功处理。
     */
    fun capture(item: SourceItemDto) {
        if (item.inLibrary || captureStateOf(item) is SourceCaptureState.InProgress) return
        val id = item.id
        captures = CaptureLedger.record(captures, id, SourceCaptureState.InProgress)
        viewModelScope.launch {
            // 结果记在这一条自己名下：用户已经去看别的条目了也不丢，列表行与再点开时都看得到
            repo.submitCapture(ShareContentMapper.mapSourceItem(item)).fold(
                onSuccess = { outcome ->
                    markInLibrary(id, outcome.item.id)
                    captures = CaptureLedger.record(captures, id, SourceCaptureState.Done(existing = outcome.isExisting))
                    onCaptured()
                },
                onFailure = { error ->
                    captures = CaptureLedger.record(captures, id, SourceCaptureState.Failed(error.toLibraryError()))
                },
            )
        }
    }

    /** 收藏失败后的重试：对正在看的那一条再收一次 */
    fun retryCapture() {
        selected?.let { capture(it) }
    }

    /** 收藏成功：只改这一条的状态（列表里那一行 + 正在看的那一条），别的条目与页码都不动 */
    private fun markInLibrary(id: String, libraryItemID: String?) {
        fun marked(entry: SourceItemDto): SourceItemDto =
            if (entry.id == id) entry.copy(inLibrary = true, libraryItemID = libraryItemID ?: entry.libraryItemID) else entry
        selected = selected?.let { marked(it) }
        (listState as? SourceListState.Ready)?.let { ready ->
            listState = ready.copy(items = ready.items.map { marked(it) })
        }
    }

    /** 断连恢复后（2026-12-01）：清单目录或当前清单失败了就重取一次 */
    fun retryIfFailed() {
        if (catalog is SourceCatalogState.Failed || listState is SourceListState.Failed) reload()
    }

    /** 从 AppViewModel 注销自己（工厂里登记时设好） */
    internal var detach: (() -> Unit)? = null

    override fun onCleared() {
        detach?.invoke()
        super.onCleared()
    }

    companion object {
        /**
         * 路由内创建：仓库与库侧共用 AppViewModel 那一个；收藏成功后回调库侧刷新侧栏计数。
         * 来源页只在已连接时可达，仓库此刻必然就绪。
         */
        fun factory(appVm: AppViewModel, sourceId: String): ViewModelProvider.Factory = viewModelFactory {
            initializer {
                SourceViewModel(
                    repo = checkNotNull(appVm.repository) { "来源页只在已连接 Curator 后可达" },
                    sourceId = sourceId,
                    onCaptured = appVm::loadSidebar,
                ).also { vm ->
                    val listener: () -> Unit = vm::retryIfFailed
                    appVm.addReconnectListener(listener)
                    vm.detach = { appVm.removeReconnectListener(listener) }
                }
            }
        }
    }
}

/** 来源清单（GET /api/v1/sources）的加载态 */
sealed interface SourceCatalogState {
    data object Loading : SourceCatalogState
    data class Ready(val sources: List<SourceEntry>) : SourceCatalogState
    data class Failed(val error: LibraryError) : SourceCatalogState
}

/** 某一页清单的条目（GET /api/v1/source-items）的加载态 */
sealed interface SourceListState {
    data object Loading : SourceListState
    data class Ready(
        val items: List<SourceItemDto>,
        val page: Int,
        val totalPages: Int,
        val loadingMore: Boolean,
    ) : SourceListState

    data class Failed(val error: LibraryError) : SourceListState
}

/** 单条收藏的状态（来源详情页顶栏图标 + 就地反馈） */
sealed interface SourceCaptureState {
    data object Idle : SourceCaptureState
    data object InProgress : SourceCaptureState
    /** 收好了：existing = 判重命中（本来就在库里，没有重复收录） */
    data class Done(val existing: Boolean) : SourceCaptureState
    data class Failed(val error: LibraryError) : SourceCaptureState
}

/** 每条各记各的收藏状态（纯函数，不改入参、返回新表） */
internal object CaptureLedger {
    fun stateOf(captures: Map<String, SourceCaptureState>, id: String): SourceCaptureState =
        captures[id] ?: SourceCaptureState.Idle

    fun record(captures: Map<String, SourceCaptureState>, id: String, state: SourceCaptureState) =
        captures + (id to state)

    /** 重新点开：做成了的不再带着（已在库签说明了），进行中与失败的留着 */
    fun reopened(captures: Map<String, SourceCaptureState>, id: String) =
        if (captures[id] is SourceCaptureState.Done) captures - id else captures

    /** 列表行上的签：收藏中 / 收藏失败；其余不出签（做成了的由「已在库」签说明） */
    fun rowTagOf(state: SourceCaptureState): String? = when (state) {
        SourceCaptureState.InProgress -> "收藏中…"
        is SourceCaptureState.Failed -> "收藏失败"
        else -> null
    }
}

/** 仓库层的 Result 失败一律已是 LibraryError；这里兜底折叠（与 AppViewModel 同式） */
private fun Throwable.toLibraryError(): LibraryError = this as? LibraryError ?: LibraryError.Unreachable(this)
