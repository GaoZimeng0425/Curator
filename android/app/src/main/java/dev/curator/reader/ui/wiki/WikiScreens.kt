package dev.curator.reader.ui.wiki

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.platform.UriHandler
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.halilibo.richtext.commonmark.Markdown
import com.halilibo.richtext.ui.material3.RichText
import dev.curator.reader.data.WikiPageDto
import dev.curator.reader.data.WikiPageSummaryDto
import dev.curator.reader.ui.common.DetailMaxWidth
import dev.curator.reader.ui.common.EmptyState
import dev.curator.reader.ui.common.ErrorPane
import dev.curator.reader.ui.common.IndexRow
import dev.curator.reader.ui.common.ScreenHeader
import dev.curator.reader.ui.common.cardDateLabel
import dev.curator.reader.ui.common.fadingEdges
import dev.curator.reader.ui.theme.LocalReaderColors
import java.time.Instant
import java.time.ZoneId

/*
 * Wiki（2026-12-01：Mac 能看的手机也要能看）：列表页 + 阅读页，与 Mac 的中栏 / 右栏同一套。
 * 页是 agent 在 Mac 那边写的综述，这里只读；页里的条目链接点了打开库里那一条。
 */

/** Wiki 页列表：顶栏 + 索引行（左更新时间｜标题 · 一句话 · 引用条数）。leading = 手机返回箭头或 pad 的侧栏按钮 */
@Composable
fun WikiListScreen(
    vm: WikiViewModel,
    leading: (@Composable () -> Unit)?,
    onOpenPage: (String) -> Unit,
    onChangeConnection: () -> Unit,
    selectedSlug: String? = null,
) {
    Column(modifier = Modifier.fillMaxSize()) {
        ScreenHeader(title = "Wiki", leading = leading)
        Box(modifier = Modifier.weight(1f)) {
            when (val state = vm.listState) {
                WikiListState.Loading -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    CircularProgressIndicator(color = LocalReaderColors.current.Tint)
                }
                is WikiListState.Failed -> ErrorPane(error = state.error, onRetry = vm::reload, onChangeConnection = onChangeConnection)
                is WikiListState.Ready -> if (state.pages.isEmpty()) {
                    EmptyState("还没有 Wiki 页。在 Mac 上问 agent「帮我查一下 X」，答案会写成一页")
                } else {
                    LazyColumn(modifier = Modifier.fillMaxSize().fadingEdges()) {
                        items(state.pages, key = { it.slug }) { page ->
                            WikiPageRow(page = page, selected = page.slug == selectedSlug, onClick = { onOpenPage(page.slug) })
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun WikiPageRow(page: WikiPageSummaryDto, selected: Boolean, onClick: () -> Unit) {
    val colors = LocalReaderColors.current
    IndexRow(onClick = onClick, selected = selected, date = cardDateLabel(page.updated)) {
        Column(modifier = Modifier.weight(1f)) {
            Text(page.title, fontSize = 14.5.sp, fontWeight = FontWeight.SemiBold, color = colors.T1, maxLines = 1, overflow = TextOverflow.Ellipsis)
            if (page.summary.isNotBlank()) {
                Spacer(Modifier.height(2.dp))
                Text(page.summary, fontSize = 12.5.sp, color = colors.T2, maxLines = 2, overflow = TextOverflow.Ellipsis)
            }
            Spacer(Modifier.height(2.dp))
            Text("引用 ${page.refCount} 条", fontSize = 11.sp, color = colors.T3)
        }
    }
}

/** 一页 Wiki：标题、更新日期、一句话，下面是 markdown 正文（只有正文限宽居中，同 Mac）。onBack = null 时是 pad 右栏 */
@Composable
fun WikiPageScreen(
    vm: WikiViewModel,
    onBack: (() -> Unit)?,
    onOpenItem: (String) -> Unit,
    onChangeConnection: () -> Unit,
) {
    val colors = LocalReaderColors.current
    val ready = vm.pageState as? WikiPageState.Ready
    Column(modifier = Modifier.fillMaxSize()) {
        ScreenHeader(
            // 标题只在正文开头出一次（同条目详情、同 Mac）
            title = "",
            leading = onBack?.let { back -> {
                IconButton(onClick = back) {
                    Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "返回", tint = colors.T2)
                }
            } },
        )
        Box(modifier = Modifier.weight(1f)) {
            when (val state = vm.pageState) {
                WikiPageState.None -> EmptyState("选择一页查看")
                WikiPageState.Loading -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    CircularProgressIndicator(color = colors.Tint)
                }
                is WikiPageState.Failed -> ErrorPane(error = state.error, onRetry = vm::retryPage, onChangeConnection = onChangeConnection)
                is WikiPageState.Ready -> WikiPageBody(page = state.page, onOpenItem = onOpenItem)
            }
        }
    }
}

@Composable
private fun WikiPageBody(page: WikiPageDto, onOpenItem: (String) -> Unit) {
    val colors = LocalReaderColors.current
    val system = LocalUriHandler.current
    // 条目链接（curator-item://<id>）交给 App 自己开；别的链接照常交给系统
    val handler = remember(system, onOpenItem) {
        object : UriHandler {
            override fun openUri(uri: String) {
                val id = wikiItemIdOf(uri)
                if (id != null) onOpenItem(id) else runCatching { system.openUri(uri) }
            }
        }
    }
    Column(
        modifier = Modifier
            .fillMaxSize()
            .fadingEdges()
            .verticalScroll(rememberScrollState())
            .padding(horizontal = 20.dp, vertical = 12.dp),
    ) {
        Text(page.title, fontSize = 22.sp, lineHeight = 30.sp, fontWeight = FontWeight.SemiBold, color = colors.T1)
        Spacer(Modifier.height(6.dp))
        Text("更新于 ${dayLabel(page.updated)} · 引用 ${page.refs.size} 条", fontSize = 12.sp, color = colors.T3)
        if (page.summary.isNotBlank()) {
            Spacer(Modifier.height(8.dp))
            Text(page.summary, fontSize = 14.sp, lineHeight = 21.sp, color = colors.T2)
        }
        Spacer(Modifier.height(14.dp))
        HorizontalDivider(color = colors.Border, thickness = 0.5.dp)
        Spacer(Modifier.height(14.dp))
        // 只有 markdown 正文限宽并居中（同 Mac：页头占满，正文封顶 760）
        Box(modifier = Modifier.fillMaxWidth(), contentAlignment = Alignment.TopCenter) {
            Box(modifier = Modifier.widthIn(max = DetailMaxWidth).fillMaxWidth()) {
                CompositionLocalProvider(LocalUriHandler provides handler) {
                    RichText { Markdown(page.markdown) }
                }
            }
        }
        Spacer(Modifier.height(24.dp))
    }
}

private fun dayLabel(epochSeconds: Long): String {
    val date = Instant.ofEpochSecond(epochSeconds).atZone(ZoneId.systemDefault()).toLocalDate()
    return "${date.monthValue}月${date.dayOfMonth}日"
}
