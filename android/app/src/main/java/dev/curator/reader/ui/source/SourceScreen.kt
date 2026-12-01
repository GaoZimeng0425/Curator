package dev.curator.reader.ui.source

import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil.compose.AsyncImage
import dev.curator.reader.data.SourceItemDto
import dev.curator.reader.data.SourceShelfDto
import dev.curator.reader.ui.common.CapsuleSegments
import dev.curator.reader.ui.common.CardSurface
import dev.curator.reader.ui.common.EmptyState
import dev.curator.reader.ui.common.ErrorPane
import dev.curator.reader.ui.common.ScreenHeader
import dev.curator.reader.ui.common.Tag
import dev.curator.reader.ui.common.fadingEdges
import dev.curator.reader.ui.common.horizontalFadingEdges
import dev.curator.reader.ui.detail.formatDurationLabel
import dev.curator.reader.ui.detail.sourceHost
import dev.curator.reader.ui.library.SkeletonList
import dev.curator.reader.ui.theme.LocalReaderColors

/**
 * 来源列表页（修订 14，DESIGN-MOBILE「来源列表屏」）：浏览 Mac 上「同步」保存下来的某一来源的清单——
 * 顶栏 `[←][来源名]`；清单切换条（胶囊分段标准件，整条横向滚动）；条目卡片列表（滚动到底自动翻页、
 * 下拉刷新只刷当前清单的第一页）。**只读**：页面上没有「同步」也没有任何批量收进库的动作，
 * 收藏只在来源条目详情页里由用户一条条点。
 * 点一条：已在库的直接开库里那条（DetailScreen），否则进来源条目详情页（[SourceDetailScreen]）。
 * 修订 15：pad 双栏下它是左栏——`leading` 换成 ☰（打开侧栏换别的范围），点中的条目在右栏出；
 * `onPreview` 告诉调用方正在预览哪一条（pad 右栏按它渲染，手机不传）；
 * `onShelfSelected` 让调用方知道清单切了（右栏里上一条的预览要收掉）。
 */
@Composable
fun SourceScreen(
    vm: SourceViewModel,
    onBack: (() -> Unit)?,
    onChangeConnection: () -> Unit,
    onOpenLibraryItem: (String) -> Unit,
    onOpenDetail: () -> Unit,
    leading: (@Composable () -> Unit)? = null,
    onPreview: (SourceItemDto) -> Unit = {},
    onShelfSelected: () -> Unit = {},
) {
    val colors = LocalReaderColors.current
    Column(modifier = Modifier.fillMaxSize()) {
        ScreenHeader(
            title = vm.source?.title ?: "来源",
            // 手机：返回箭头；pad 双栏：调用方给的 ☰
            leading = leading ?: onBack?.let { back -> {
                IconButton(onClick = back) {
                    Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "返回", tint = colors.T2)
                }
            } },
        )
        // 顶栏区结构恒定（总规矩 5）：清单切换条常驻、不随加载态增减——清单目录未就绪 / 没有清单时只是空着
        ShelfBar(
            shelves = vm.source?.shelves.orEmpty(),
            selectedId = vm.shelfId,
            onSelect = { id ->
                vm.selectShelf(id)
                onShelfSelected()
            },
        )
        Box(modifier = Modifier.weight(1f)) {
            when (val catalog = vm.catalog) {
                SourceCatalogState.Loading -> SkeletonList()
                is SourceCatalogState.Failed -> ErrorPane(
                    error = catalog.error,
                    onRetry = vm::reload,
                    onChangeConnection = onChangeConnection,
                )
                is SourceCatalogState.Ready -> SourceContent(
                    vm = vm,
                    onChangeConnection = onChangeConnection,
                    onOpenLibraryItem = onOpenLibraryItem,
                    onOpenDetail = onOpenDetail,
                    onPreview = onPreview,
                )
            }
        }
    }
}

// MARK: 清单切换条

/** 胶囊分段段内字号（标准件刻度） */
private const val SEGMENT_FONT_SP = 12f

/** 每段两侧留白合计（段宽 = 文字宽 + 这一段） */
private const val SEGMENT_PADDING_DP = 28f

/** 段宽上限 168dp 下文字可用的 em（按 fontScale=1 计，实际再除以系统字体缩放） */
private const val SEGMENT_MAX_TEXT_EM = 140f / SEGMENT_FONT_SP

/**
 * 清单切换条：胶囊分段标准件在横向滚动里——段多到一行放不下时整条横向滚动（与 Mac 端 tab 条同口径）。
 * 每段宽度跟着自己的文字走（2026-12-01 用户裁决，同 Mac）；超上限的标题截断。
 * 高度恒定（总规矩 5），没有清单时空着。
 */
@Composable
private fun ShelfBar(shelves: List<SourceShelfDto>, selectedId: String?, onSelect: (String) -> Unit) {
    val fontScale = LocalDensity.current.fontScale
    Box(
        modifier = Modifier.fillMaxWidth().heightIn(min = 52.dp),
        contentAlignment = Alignment.CenterStart,
    ) {
        if (shelves.isNotEmpty()) {
            val labels = shelves.map { fitShelfLabel(it.title, maxEm = SEGMENT_MAX_TEXT_EM / fontScale) }
            // 每段宽度跟着自己的文字走（2026-12-01 用户：「tab 切换宽度不对, 应该跟着文字走」；同 Mac 的胶囊分段）
            val segmentWidths: List<Dp> = labels.map { label ->
                (emWidthOf(label) * SEGMENT_FONT_SP * fontScale + SEGMENT_PADDING_DP).dp.coerceAtLeast(44.dp)
            }
            val scroll = rememberScrollState()
            Row(
                modifier = Modifier
                    // 一行放不下时，还能滑的那一侧渐隐（2026-12-01，同 Mac）
                    .horizontalFadingEdges(scroll)
                    .horizontalScroll(scroll)
                    .padding(horizontal = 20.dp, vertical = 5.dp),
            ) {
                CapsuleSegments(
                    options = labels,
                    selected = shelves.indexOfFirst { it.id == selectedId }.coerceAtLeast(0),
                    onSelect = { index -> onSelect(shelves[index].id) },
                    segmentWidths = segmentWidths,
                )
            }
        }
    }
}

/** 字宽（em）按上界估：中日韩 / 全角 1，字母 0.9，数字 0.6，其余（空格、标点）0.35——宁可略宽不折行 */
internal fun emOf(c: Char): Float = when {
    c.code >= 0x2E80 -> 1f
    c in 'a'..'z' || c in 'A'..'Z' -> 0.9f
    c in '0'..'9' -> 0.6f
    else -> 0.35f
}

internal fun emWidthOf(text: String): Float = text.fold(0f) { width, c -> width + emOf(c) }

/** 段宽上限内放得下就原样；放不下从尾部截到放得下再加省略号 */
internal fun fitShelfLabel(label: String, maxEm: Float): String {
    if (emWidthOf(label) <= maxEm) return label
    var end = label.length
    while (end > 0 && emWidthOf(label.take(end)) + emOf('…') > maxEm) end--
    return label.take(end) + "…"
}

// MARK: 内容区

/** 清单目录就绪后的内容区：没同步过 → 空态；同步过 → 当前清单的条目（骨架 / 失败 / 列表） */
@Composable
private fun SourceContent(
    vm: SourceViewModel,
    onChangeConnection: () -> Unit,
    onOpenLibraryItem: (String) -> Unit,
    onOpenDetail: () -> Unit,
    onPreview: (SourceItemDto) -> Unit,
) {
    val source = vm.source
    // 整栏说明与 Mac 上这个目录说的一致（2026-12-01）：B 站登录过期 = 登录入口（登录在 Mac 上做），
    // 没同步过 = 去 Mac 上点同步；上次同步没做成时带上原因
    val wholePane = when {
        source == null -> "还没有同步过，在 Mac 上点同步"
        source.loginRequired -> "还没有登录 B 站，在 Mac 上登录后才能同步"
        !source.synced -> source.syncFailure?.let { "上次同步没做成：$it" } ?: "还没有同步过，在 Mac 上点同步"
        else -> null
    }
    if (wholePane != null) {
        // 下拉可重新看（刷清单目录）
        PullToRefreshBox(
            isRefreshing = vm.refreshing,
            onRefresh = vm::refresh,
            modifier = Modifier.fillMaxSize(),
        ) {
            EmptyState(wholePane)
        }
        return
    }
    Box(Modifier.fillMaxSize()) {
        SourceListPane(
            vm = vm,
            onChangeConnection = onChangeConnection,
            onOpenLibraryItem = onOpenLibraryItem,
            onOpenDetail = onOpenDetail,
            onPreview = onPreview,
        )
        // 有保存的列表、但上一次同步没做成：列表照常看，底部说明原因（同 Mac 底部胶囊）
        source?.syncFailure?.let { SyncFailureNote("上次同步没做成：$it", Modifier.align(Alignment.BottomCenter)) }
    }
}

/** 底部一行说明：上次同步没做成的原因 */
@Composable
private fun SyncFailureNote(text: String, modifier: Modifier) {
    val colors = LocalReaderColors.current
    Text(
        text = text,
        fontSize = 12.sp,
        color = colors.T2,
        maxLines = 2,
        overflow = TextOverflow.Ellipsis,
        modifier = modifier
            .padding(horizontal = 20.dp, vertical = 12.dp)
            .clip(RoundedCornerShape(16.dp))
            .background(colors.Surf2)
            .padding(horizontal = 14.dp, vertical = 8.dp),
    )
}

/** 当前清单的条目（骨架 / 失败 / 列表） */
@Composable
private fun SourceListPane(
    vm: SourceViewModel,
    onChangeConnection: () -> Unit,
    onOpenLibraryItem: (String) -> Unit,
    onOpenDetail: () -> Unit,
    onPreview: (SourceItemDto) -> Unit,
) {
    when (val state = vm.listState) {
        SourceListState.Loading -> SkeletonList()
        is SourceListState.Failed -> ErrorPane(
            error = state.error,
            onRetry = vm::reload,
            onChangeConnection = onChangeConnection,
        )
        is SourceListState.Ready -> PullToRefreshBox(
            isRefreshing = vm.refreshing,
            onRefresh = vm::refresh,
            modifier = Modifier.fillMaxSize(),
        ) {
            SourceItemList(
                state = state,
                vm = vm,
                onOpenLibraryItem = onOpenLibraryItem,
                onOpenDetail = onOpenDetail,
                onPreview = onPreview,
            )
        }
    }
}

@Composable
private fun SourceItemList(
    state: SourceListState.Ready,
    vm: SourceViewModel,
    onOpenLibraryItem: (String) -> Unit,
    onOpenDetail: () -> Unit,
    onPreview: (SourceItemDto) -> Unit,
) {
    val colors = LocalReaderColors.current
    val listState = rememberLazyListState()
    // 滚动接近尾部（最后 8 项内）即请求下一页——分页口径同库列表，由服务端 meta 驱动
    val shouldLoadMore by remember {
        derivedStateOf {
            val last = listState.layoutInfo.visibleItemsInfo.lastOrNull()?.index ?: 0
            val total = listState.layoutInfo.totalItemsCount
            total > 0 && last >= total - 8
        }
    }
    LaunchedEffect(shouldLoadMore, state.page, state.totalPages) {
        if (shouldLoadMore) vm.loadNextPage()
    }

    LazyColumn(
        state = listState,
        modifier = Modifier.fillMaxSize().fadingEdges(),
        contentPadding = PaddingValues(bottom = 24.dp),
    ) {
        if (state.items.isEmpty()) {
            item {
                Box(Modifier.fillMaxWidth().padding(vertical = 48.dp), contentAlignment = Alignment.Center) {
                    EmptyState("这一页没有内容")
                }
            }
        } else {
            items(state.items, key = { it.id }) { entry ->
                SourceItemRow(
                    entry = entry,
                    captureTag = CaptureLedger.rowTagOf(vm.captureStateOf(entry)),
                    onClick = {
                        // 已在库（且知道库里那条的 id）→ 开库里那条；否则看来源条目自己的详情
                        val libraryId = entry.libraryItemID
                        if (entry.inLibrary && libraryId != null) {
                            onOpenLibraryItem(libraryId)
                        } else {
                            vm.open(entry)
                            onOpenDetail()
                            onPreview(entry)
                        }
                    },
                )
            }
        }
        if (state.loadingMore) {
            item {
                Box(Modifier.fillMaxWidth().padding(12.dp), contentAlignment = Alignment.Center) {
                    CircularProgressIndicator(color = colors.Tint, modifier = Modifier.padding(4.dp).width(22.dp))
                }
            }
        }
    }
}

// MARK: 条目卡片

/**
 * 时长签文案：与库里条目同一个格式（同一个函数 [formatDurationLabel]，h:mm:ss / mm:ss）；
 * 0 / 负 / 缺省不出（Mac 端 durationLabel 口径）。
 */
internal fun formatSourceDuration(seconds: Int?): String? = formatDurationLabel(seconds)

/**
 * 来源条目行：条目卡片标准件的骨架（CardSurface + 48dp 封面位 + 标题 + 描述 + 描边签，刻度同 ItemRow）。
 * 封面 → 标题（2 行）→ 描述 summary（2 行）→ 签行 `[时长签][已在库签 / 收藏中 / 收藏失败签]` → 脚注（视频 = UP 主，网址 = 域名或所在子文件夹）。
 */
@Composable
private fun SourceItemRow(entry: SourceItemDto, captureTag: String?, onClick: () -> Unit) {
    val colors = LocalReaderColors.current
    CardSurface(onClick = onClick) {
        SourceCover(model = entry.cover, placeholder = if (entry.isVideo) "视" else "网")
        Spacer(Modifier.width(13.dp))
        Column(modifier = Modifier.weight(1f)) {
            Text(
                entry.title,
                fontSize = 14.5.sp,
                fontWeight = FontWeight.Medium,
                color = colors.T1,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
            )
            entry.summary?.takeIf { it.isNotBlank() }?.let { summary ->
                Spacer(Modifier.height(2.dp))
                Text(
                    summary,
                    fontSize = 12.sp,
                    color = colors.T2,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                )
            }
            val duration = formatSourceDuration(entry.duration)
            if (duration != null || entry.inLibrary || captureTag != null) {
                Spacer(Modifier.height(6.dp))
                Row(verticalAlignment = Alignment.CenterVertically) {
                    if (duration != null) {
                        Tag(duration)
                        Spacer(Modifier.width(6.dp))
                    }
                    if (entry.inLibrary) {
                        Tag("已在库")
                    } else if (captureTag != null) {
                        // 收藏中 / 收藏失败：离开了详情页也看得到这一条没收上
                        Tag(captureTag)
                    }
                }
            }
            sourceFootnoteOf(entry)?.let { footnote ->
                Spacer(Modifier.height(4.dp))
                Text(footnote, fontSize = 11.sp, color = colors.T3, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
    }
}

/** 脚注：视频 = UP 主；网址 = 所在的子文件夹 / Space，没有就域名（与 Mac 端卡片的脚行同口径） */
internal fun sourceFootnoteOf(entry: SourceItemDto): String? = when {
    entry.isVideo -> entry.author?.takeIf { it.isNotBlank() }?.let { "UP 主：$it" }
    else -> entry.origin?.takeIf { it.isNotBlank() } ?: sourceHost(entry.url)
}

/** 封面位（刻度同 ItemRow 的封面：48dp · 12dp 圆角 · Surf2 占位）；清单只带远程封面地址，没有就出占位字 */
@Composable
private fun SourceCover(model: Any?, placeholder: String) {
    val colors = LocalReaderColors.current
    Box(
        modifier = Modifier
            .clip(RoundedCornerShape(12.dp))
            .background(colors.Surf2)
            .size(48.dp),
        contentAlignment = Alignment.Center,
    ) {
        if (model != null) {
            AsyncImage(
                model = model,
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier.size(48.dp),
            )
        } else {
            Text(placeholder, fontSize = 15.sp, color = colors.T2)
        }
    }
}
