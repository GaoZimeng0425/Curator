package dev.curator.reader.ui.source

import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.outlined.ArrowOutward
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.curator.reader.data.SourceItemDto
import dev.curator.reader.ui.common.DetailCoverImage
import dev.curator.reader.ui.common.DetailMaxWidth
import dev.curator.reader.ui.common.EmptyState
import dev.curator.reader.ui.common.GhostButton
import dev.curator.reader.ui.common.ScreenHeader
import dev.curator.reader.ui.common.Tag
import dev.curator.reader.ui.detail.externalOpenUri
import dev.curator.reader.ui.detail.sourceHost
import dev.curator.reader.ui.theme.LocalReaderColors

/**
 * 来源条目详情页（修订 14，DESIGN-MOBILE「来源详情屏」）：**不在库里的**来源条目的预览——清单只保存了元数据，
 * 所以没有正文区，也不嵌 WebView（本机系统 WebView 很旧）；要看原内容走来源行跳出 App。
 * 顶栏 `[←][标题截断][收藏]`：「收藏」是用户亲手点的那一下才收（POST /capture，与分享收录同一条路由），
 * 成功就地 ✓、按钮换成不可再点的「已在库」；失败就地给原因 + 重试；进行中原位转圈、不可重复点。
 * 已在库且知道库里那条 id 的条目不进这一页（列表里直接开库里那条的详情）；在库但没拿到 id 的进来只读（顶栏已是「已在库」）。
 * 修订 15：pad 双栏下它是右栏（onBack = null，不放返回箭头——左栏的列表常显）。
 */
@Composable
fun SourceDetailScreen(vm: SourceViewModel, onBack: (() -> Unit)?) {
    val item = vm.selected
    // 修订 15：整个详情收在最宽 [DetailMaxWidth] 的列里、居中（同库详情）；栏更窄时铺满，不变
    Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) {
        Column(modifier = Modifier.widthIn(max = DetailMaxWidth).fillMaxHeight()) {
            SourceDetailTopBar(vm = vm, item = item, onBack = onBack)
            Box(modifier = Modifier.fillMaxWidth().weight(1f)) {
                if (item == null) {
                    // 进程被回收后直接落回这一页：选中的那一条已不在内存里——回列表重新点开
                    EmptyState("这条不在了")
                } else {
                    SourceDetailContent(vm = vm, item = item)
                }
            }
        }
    }
}

// MARK: 顶栏

@Composable
private fun SourceDetailTopBar(vm: SourceViewModel, item: SourceItemDto?, onBack: (() -> Unit)?) {
    val colors = LocalReaderColors.current
    ScreenHeader(
        title = item?.title ?: "条目",
        leading = onBack?.let { back -> {
            IconButton(onClick = back) {
                Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "返回", tint = colors.T2)
            }
        } },
        trailing = {
            if (item != null) {
                when (vm.captureStateOf(item)) {
                    // 收藏进行中：原位换成 16dp 转圈；仍占着图标钮的槽位（不可点），标题不抖
                    SourceCaptureState.InProgress -> IconButton(onClick = {}, enabled = false) {
                        CircularProgressIndicator(
                            modifier = Modifier.size(16.dp).testTag("source-capture-progress"),
                            strokeWidth = 2.dp,
                            color = colors.T2,
                        )
                    }
                    else -> if (item.inLibrary) {
                        InLibraryMark()
                    } else {
                        IconButton(
                            onClick = { vm.capture(item) },
                            modifier = Modifier.testTag("source-capture-button"),
                        ) {
                            Icon(Icons.Filled.Add, contentDescription = "收藏", tint = colors.T2)
                        }
                    }
                }
            }
        },
    )
}

/** 「已在库」态：图标动作区里一枚不可点的标记（对勾 + 文案），取代「收藏」按钮 */
@Composable
private fun InLibraryMark() {
    val colors = LocalReaderColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier.testTag("source-in-library-mark"),
    ) {
        Icon(Icons.Filled.Check, contentDescription = null, tint = colors.T2, modifier = Modifier.size(16.dp))
        Spacer(Modifier.width(4.dp))
        Text("已在库", fontSize = 12.sp, color = colors.T2)
    }
}

// MARK: 内容

/** 内容序（DESIGN-MOBILE「来源详情屏」）：封面 16:9 → 标题 → 来源行 → 收藏反馈 → 描述 → meta 行 → UP 主行（视频）→ 底部 24dp */
@Composable
private fun SourceDetailContent(vm: SourceViewModel, item: SourceItemDto) {
    val colors = LocalReaderColors.current
    val context = LocalContext.current
    // 「打开原链接」外跳失败的就地提示（来源行下一行，应用内反馈）
    var openError by remember { mutableStateOf(false) }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(horizontal = 20.dp, vertical = 12.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        SourceDetailCover(model = item.cover)

        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(item.title, fontSize = 19.sp, lineHeight = 26.sp, fontWeight = FontWeight.SemiBold, color = colors.T1)
            if (isWebLink(item.url)) {
                SourceLink(url = item.url, onOpen = { openError = !openSource(context, item.url) })
            }
            if (openError) {
                Text(
                    "没有能打开这个链接的应用",
                    fontSize = 12.sp,
                    color = colors.Err,
                    modifier = Modifier.testTag("source-open-error"),
                )
            }
        }

        CaptureFeedback(vm = vm, item = item)

        item.summary?.takeIf { it.isNotBlank() }?.let { summary ->
            Text(summary, fontSize = 13.sp, lineHeight = 19.sp, color = colors.T2)
        }

        MetaRow(item = item)

        if (item.isVideo) {
            item.author?.takeIf { it.isNotBlank() }?.let { author ->
                Text("UP 主：$author", fontSize = 12.sp, color = colors.T2)
            }
        }

        Spacer(Modifier.height(24.dp))
    }
}

/** 收藏结果的就地反馈（禁止系统通知）：成功 ✓ 一行（与分享面板同一口径）；失败 = 原因 + 重试，绝不自动重发 */
@Composable
private fun CaptureFeedback(vm: SourceViewModel, item: SourceItemDto) {
    val colors = LocalReaderColors.current
    when (val capture = vm.captureStateOf(item)) {
        is SourceCaptureState.Done -> Text(
            if (capture.existing) "✓ 已在库（没有重复收录）" else "✓ 已收录 → 待整理",
            fontSize = 14.sp,
            color = colors.T1,
            modifier = Modifier.testTag("source-capture-result"),
        )
        is SourceCaptureState.Failed -> Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(
                capture.error.message ?: "收藏失败",
                fontSize = 13.sp,
                color = colors.Err,
                modifier = Modifier.testTag("source-capture-result"),
            )
            GhostButton(
                text = "重试",
                onClick = vm::retryCapture,
                modifier = Modifier.testTag("source-capture-retry"),
            )
        }
        SourceCaptureState.Idle, SourceCaptureState.InProgress -> Unit
    }
}

/** meta 行：`[类型签][时长签] ←weight→ 来源标签 11sp T3 右对齐`（与库详情 meta 行同排法，右端的日期位换成来源标签） */
@Composable
private fun MetaRow(item: SourceItemDto) {
    val colors = LocalReaderColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Tag(sourceTypeTitle(item.isVideo))
        formatSourceDuration(item.duration)?.let { duration -> Tag(duration) }
        Text(
            item.sourceTag,
            fontSize = 11.sp,
            color = colors.T3,
            textAlign = TextAlign.End,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f),
        )
    }
}

/** 详情头图：清单只带远程封面地址，无封面不占位，加载失败静默收起；画法是共用的 [DetailCoverImage]（修订 15） */
@Composable
private fun SourceDetailCover(model: Any?) {
    DetailCoverImage(model)
}

/** 来源行（总规矩 1：「打开原链接」= 标题下方一行 `↗ 域名`，点了跳出 App）；视觉与库详情的来源行一致，clip 先于 clickable */
@Composable
private fun SourceLink(url: String, onOpen: () -> Unit) {
    val colors = LocalReaderColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .clip(RoundedCornerShape(8.dp))
            .clickable(onClick = onOpen)
            .padding(vertical = 2.dp)
            .testTag("source-detail-link"),
    ) {
        Icon(
            Icons.Outlined.ArrowOutward,
            contentDescription = null,
            tint = colors.T2,
            modifier = Modifier.size(14.dp),
        )
        Spacer(Modifier.width(5.dp))
        Text(sourceHost(url) ?: "打开原链接", fontSize = 12.sp, color = colors.T2)
    }
}

// MARK: 外跳

/** 只有 http(s) 链接才出来源行（浏览器内部页 dia:// 之类跳不出去） */
internal fun isWebLink(url: String?): Boolean =
    url != null && (url.startsWith("http://") || url.startsWith("https://"))

/** 「打开原链接」：先试外跳地址（B 站 BV 视频 = App 深链，取 WebViews.kt 现成的 externalOpenUri），无接收方退回网页地址。 */
private fun openSource(context: Context, url: String): Boolean {
    val target = externalOpenUri(url)
    return openExternal(context, target) || (target != url && openExternal(context, url))
}

/** 外部打开（默认浏览器 / 声明了该链接的 App）；无接收方不抛异常，返回 false 就地提示 */
private fun openExternal(context: Context, uri: String): Boolean = runCatching {
    context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(uri)))
    true
}.getOrDefault(false)
