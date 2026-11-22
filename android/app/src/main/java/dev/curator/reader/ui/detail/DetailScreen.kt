package dev.curator.reader.ui.detail

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.halilibo.richtext.commonmark.Markdown
import com.halilibo.richtext.ui.material3.RichText
import dev.curator.reader.data.ItemDetail
import dev.curator.reader.ui.AppViewModel
import dev.curator.reader.ui.DetailState
import dev.curator.reader.ui.common.ErrorPane
import dev.curator.reader.ui.common.GhostButton
import dev.curator.reader.ui.common.ScreenHeader
import dev.curator.reader.ui.common.Tag
import dev.curator.reader.ui.theme.C
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter

/**
 * 详情屏（FR2.2/FR5.1/FR6.1，Grok 风）：元数据区（描边小签，无 AssistChip）+
 * markdown 正文 + B 站内嵌播放 + 「正文|原文」胶囊切换（选中=浅底黑字）。
 */
@Composable
fun DetailScreen(
    vm: AppViewModel,
    onBack: (() -> Unit)?,
    onChangeConnection: () -> Unit,
) {
    val state = vm.detailState
    Column(modifier = Modifier.fillMaxSize()) {
        DetailTopBar(vm = vm, onBack = onBack)
        when (state) {
            is DetailState.None -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                Text("选择一个条目查看", fontSize = 13.sp, color = C.T2)
            }
            is DetailState.Loading -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                CircularProgressIndicator(color = C.Tint)
            }
            is DetailState.Failed -> ErrorPane(
                error = state.error,
                onRetry = vm::retryDetail,
                onChangeConnection = onChangeConnection,
            )
            is DetailState.Ready -> DetailContent(vm = vm, state = state)
        }
    }
}

@Composable
private fun DetailTopBar(vm: AppViewModel, onBack: (() -> Unit)?) {
    val ready = vm.detailState as? DetailState.Ready
    ScreenHeader(
        title = "条目",
        leading = if (onBack != null) {
            {
                // 手机态由 NavHost 进栈，需要返回；pad 双栏（onBack=null）不显示
                IconButton(onClick = onBack) {
                    Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "返回", tint = C.T2)
                }
            }
        } else {
            null
        },
        trailing = {
            // 「正文 | 原文」切换（FR6.1）——herdr chip 语言：选中浅底黑字，未选中描边
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                ChipToggle(
                    label = "正文",
                    selected = ready?.viewingOriginal == false,
                    enabled = ready != null,
                    onClick = { if (ready?.viewingOriginal == true) vm.toggleOriginal() },
                )
                ChipToggle(
                    label = "原文",
                    selected = ready?.viewingOriginal == true,
                    enabled = ready != null,
                    onClick = { if (ready?.viewingOriginal == false) vm.toggleOriginal() },
                )
            }
        },
    )
}

/** 胶囊切换钮（正文/原文）：选中=浅底黑字；未选中=透明底+描边（herdr chip 语言）。 */
@Composable
private fun ChipToggle(label: String, selected: Boolean, enabled: Boolean, onClick: () -> Unit) {
    Box(
        modifier = Modifier
            .clip(RoundedCornerShape(50))
            .background(if (selected) C.Light else androidx.compose.ui.graphics.Color.Transparent)
            .border(
                1.dp,
                if (selected) androidx.compose.ui.graphics.Color.Transparent else C.Border,
                RoundedCornerShape(50),
            )
            .clickable(enabled = enabled, onClick = onClick)
            .padding(horizontal = 12.dp, vertical = 6.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            label,
            fontSize = 12.sp,
            fontWeight = if (selected) FontWeight.Medium else FontWeight.Normal,
            color = if (selected) C.OnLight else C.T2,
        )
    }
}

@Composable
private fun DetailContent(vm: AppViewModel, state: DetailState.Ready) {
    val detail = state.detail
    val uriHandler = LocalUriHandler.current

    if (state.viewingOriginal) {
        // FR6.1：隔离 WebView 直载原 URL；无链接条目回正文并提示
        val url = detail.url
        if (url != null) {
            OriginalWebView(url = url, modifier = Modifier.fillMaxSize())
        } else {
            Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                Text("此条目没有原链接", fontSize = 13.sp, color = C.T2)
            }
        }
        return
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(horizontal = 20.dp, vertical = 12.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Text(detail.title, fontSize = 19.sp, lineHeight = 26.sp, fontWeight = FontWeight.SemiBold, color = C.T1)

        // B 站内嵌播放（FR5.1）：BV 形态才内嵌；av/其它形态给「在 B 站打开」
        val bvid = bvidOf(detail.url)
        if (detail.type == "videoLink" && detail.url != null) {
            if (bvid != null) {
                BiliPlayer(bvid = bvid)
            } else if (detail.url.contains("bilibili.com")) {
                GhostButton(text = "在 B 站打开", onClick = { uriHandler.openUri(detail.url) })
            }
        }

        MetadataBlock(detail = detail)

        if (detail.note.isNotBlank()) {
            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                SectionLabel("笔记")
                Text(detail.note, fontSize = 14.5.sp, lineHeight = 21.sp, color = C.T1)
            }
        }

        MarkdownBody(body = detail.body)

        detail.url?.let { url ->
            GhostButton(text = "打开原链接", onClick = { uriHandler.openUri(url) })
        }
        Spacer(Modifier.height(24.dp))
    }
}

/** 元数据区（FR2.2，Grok 风）：描边小签行 + 次级字段；不做星标/状态操作（范围外） */
@Composable
private fun MetadataBlock(detail: ItemDetail) {
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            Tag(typeTitle(detail.type))
            detail.status?.let { status -> Tag(statusTitle(status)) }
            detail.duration?.let { duration -> Tag(formatDuration(duration)) }
        }
        detail.description?.let { description ->
            Text(description, fontSize = 14.5.sp, lineHeight = 21.sp, color = C.T2)
        }
        if (detail.tags.isNotEmpty()) {
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                detail.tags.take(6).forEach { Tag(it) }
            }
        }
        detail.author?.let { author ->
            Text("UP 主：$author", fontSize = 12.sp, color = C.T2)
        }
        Text(
            "收藏于 ${formatDateTime(detail.created)}",
            fontSize = 11.sp,
            color = C.T3,
        )
    }
}

@Composable
private fun SectionLabel(title: String) {
    Text(title, fontSize = 11.sp, color = C.T3)
}

@Composable
private fun MarkdownBody(body: String) {
    if (body.isBlank()) return
    RichText {
        Markdown(body)
    }
}

// MARK: 展示格式化（对齐 Mac 端文案口径）

private fun typeTitle(raw: String): String = when (raw) {
    "product" -> "产品"
    "techStack" -> "技术栈"
    "designImage" -> "设计图"
    "article" -> "文章"
    "videoLink" -> "视频"
    else -> raw
}

private fun statusTitle(raw: String): String = when (raw) {
    "wants" -> "想试"
    "tried" -> "已装"
    "using" -> "在用"
    "abandoned" -> "放弃"
    else -> raw
}

private val dateTimeFormatter = DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm")

private fun formatDateTime(epochSeconds: Long): String =
    Instant.ofEpochSecond(epochSeconds).atZone(ZoneId.systemDefault()).format(dateTimeFormatter)

private fun formatDuration(seconds: Int): String {
    val h = seconds / 3600
    val m = (seconds / 60) % 60
    val s = seconds % 60
    return if (h > 0) "%d:%02d:%02d".format(h, m, s) else "%02d:%02d".format(m, s)
}
