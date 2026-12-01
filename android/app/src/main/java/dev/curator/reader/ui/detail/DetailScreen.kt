package dev.curator.reader.ui.detail

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.zIndex
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.FolderOpen
import androidx.compose.material.icons.outlined.ArrowOutward
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.RectangleShape
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.toArgb
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.webkit.WebView
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.halilibo.richtext.commonmark.Markdown
import com.halilibo.richtext.ui.material3.RichText
import dev.curator.reader.data.ConnectionPayload
import dev.curator.reader.data.ItemDetail
import dev.curator.reader.ui.AppViewModel
import dev.curator.reader.ui.DetailState
import dev.curator.reader.ui.TreeState
import dev.curator.reader.ui.common.CapsuleSegments
import dev.curator.reader.ui.common.DetailCoverImage
import dev.curator.reader.ui.common.DetailMaxWidth
import dev.curator.reader.ui.common.DirectoryPickerList
import dev.curator.reader.ui.common.ErrorPane
import dev.curator.reader.ui.common.GhostButton
import dev.curator.reader.ui.common.ScreenHeader
import dev.curator.reader.ui.common.Tag
import dev.curator.reader.ui.theme.LocalReaderColors
import dev.curator.reader.ui.theme.ReaderColors
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter

/**
 * 详情屏（FR2.2/FR5.1/FR6.1，Grok 风 + DESIGN-MOBILE v1.2 修订 3/5）：
 * 顶栏 = [返回][条目标题单行截断][📁 移动][正文|原文 胶囊]（正文流零操作按钮）；
 * 正文态 = 16:9 头图 + 标题 + 来源行（打开原链接）+ meta 三行重排 + B 站内嵌播放 + 笔记 + markdown；
 * 原文态 = 隔离 WebView 直载原 URL，顶栏下 2dp 细进度条；顶栏两态一致（标题不变）。
 */
@Composable
fun DetailScreen(
    vm: AppViewModel,
    onBack: (() -> Unit)?,
    onChangeConnection: () -> Unit,
) {
    val colors = LocalReaderColors.current
    val state = vm.detailState
    val ready = state as? DetailState.Ready
    var showMoveSheet by remember { mutableStateOf(false) }

    // 组件切换改造（2026-11-23）：正文滚动态与原文 WebView 提升到本层常驻——
    // 正文/原文互斥切换只换可见层，正文滚动位置保留、原文不重载（保活实例）。
    val bodyScroll = rememberScrollState()
    val progressState = remember { mutableStateOf(100) }
    val originalUrl = if (ready?.detail?.url != null) ready.detail.url else null
    val originalWebView =
        if (originalUrl != null) {
            rememberOriginalWebView(
                url = originalUrl,
                progress = progressState,
                backgroundColorArgb = colors.Bg.toArgb(),
                darkContent = colors.isDark,
            )
        } else {
            null
        }
    LaunchedEffect(ready?.viewingOriginal, originalUrl) {
        if (ready?.viewingOriginal != true || originalUrl == null) progressState.value = 100
    }

    // 顶栏区结构恒定（总规矩 5）：顶栏与内容区之间不放条件组合的结构行——行的插入/移除
    // 会顶动内容区。内容区由 weight(1f) 定界，进度条是内容区顶缘的**常驻覆层**
    // （alpha 门控显隐，不参与布局）。
    val onMove = remember { { showMoveSheet = true } }
    // 修订 15：整个详情（顶栏 + 内容）收在最宽 [DetailMaxWidth] 的列里、水平居中——pad 的宽栏上顶栏与正文
    // 共用一条左缘，正文行长照 Mac 端的口径；栏比它窄（手机）时铺满，不变
    Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) {
        Column(modifier = Modifier.widthIn(max = DetailMaxWidth).fillMaxHeight()) {
            DetailTopBar(vm = vm, onBack = onBack, onMove = onMove)
            Box(modifier = Modifier.fillMaxWidth().weight(1f)) {
                when (state) {
                    is DetailState.None -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                        Text("选择一个条目查看", fontSize = 13.sp, color = colors.T2)
                    }
                    is DetailState.Loading -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                        CircularProgressIndicator(color = colors.Tint)
                    }
                    is DetailState.Failed -> ErrorPane(
                        error = state.error,
                        onRetry = vm::retryDetail,
                        onChangeConnection = onChangeConnection,
                    )
                    is DetailState.Ready -> DetailContent(
                        vm = vm,
                        state = state,
                        bodyScroll = bodyScroll,
                        originalWebView = originalWebView,
                        backgroundColorArgb = colors.Bg.toArgb(),
                        darkContent = colors.isDark,
                    )
                }
                // v1.2 修订 5→6：顶栏下 2dp 细进度条（Tint 条 + Surf2 轨），完成即隐——
                // 常驻覆层贴内容区顶缘（视觉位置不变），只在原文态且 <100 时 alpha 可见
                LinearProgressIndicator(
                    progress = { progressState.value / 100f },
                    modifier = Modifier
                        .align(Alignment.TopCenter)
                        .fillMaxWidth()
                        .height(2.dp)
                        .alpha(
                            if (ready?.viewingOriginal == true && originalWebView != null && progressState.value < 100) 1f else 0f,
                        ),
                    color = colors.Tint,
                    trackColor = colors.Surf2,
                )
            }
        }
    }

    // v1.2 修订 3：移动入口上收顶栏 📁——sheet 由顶栏触发，正文/原文两态都可用
    if (showMoveSheet && ready != null) {
        MoveSheet(
            vm = vm,
            detail = ready.detail,
            onDismiss = { showMoveSheet = false },
        )
    }
}

/**
 * pad 双栏右栏的空态（修订 15）：还没点过条目。顶栏留空但高度不变（顶栏区结构恒定，总规矩 5），
 * 中间一句——同 [DetailState.None] 的文案。
 */
@Composable
internal fun DetailPlaceholder() {
    val colors = LocalReaderColors.current
    Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) {
        Column(modifier = Modifier.widthIn(max = DetailMaxWidth).fillMaxHeight()) {
            ScreenHeader(title = "")
            Box(modifier = Modifier.fillMaxWidth().weight(1f), contentAlignment = Alignment.Center) {
                Text("选择一个条目查看", fontSize = 13.sp, color = colors.T2)
            }
        }
    }
}

@Composable
private fun DetailTopBar(vm: AppViewModel, onBack: (() -> Unit)?, onMove: () -> Unit) {
    val colors = LocalReaderColors.current
    val ready = vm.detailState as? DetailState.Ready
    // v1.2 修订 3：标题 = 条目标题（单行截断），无 ready 回退「条目」
    // v1.2 修订 8（2026-11-23 用户裁决「标题没必要变」）：正文/原文两态标题一致——
    // 切换只换内容区，顶栏（标题、字重、颜色）零变化。
    // v1.2 修订 11（2026-11-24 用户裁决「打开原文为什么要放在 topbar 里」）：顶栏构成
    // 回到原型确认态 [返回][标题][📁][胶囊]——「打开原链接」不放顶栏；放哪待用户裁决。
        // 标题：条目标题（单行截断），详情未就绪时手机上回退「条目」；pad 双栏的空右栏（onBack = null）
        // 顶栏留空——保持高度，但不写一个并不存在的「条目」（修订 15）
        ScreenHeader(
            title = ready?.detail?.title ?: if (onBack != null) "条目" else "",
        leading = if (onBack != null) {
            {
                // 手机态由 NavHost 进栈，需要返回；pad 双栏（onBack=null）不显示
                IconButton(onClick = onBack) {
                    Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "返回", tint = colors.T2)
                }
            }
        } else {
            null
        },
        trailing = {
            Row(verticalAlignment = Alignment.CenterVertically) {
                // v1.2 修订 3：移动动作进顶栏 📁；移动中转 16dp spinner
                if (ready != null) {
                    if (vm.moving) {
                        CircularProgressIndicator(
                            modifier = Modifier.size(16.dp).testTag("detail-move-button"),
                            strokeWidth = 2.dp,
                            color = colors.T2,
                        )
                    } else {
                        IconButton(
                            onClick = onMove,
                            modifier = Modifier.testTag("detail-move-button"),
                        ) {
                            Icon(Icons.Filled.FolderOpen, contentDescription = "移动", tint = colors.T2)
                        }
                    }
                }
                // 「正文 | 原文」一体式胶囊（2026-11-23 对齐 Mac 端 CapsuleSegmentPicker）；
                // 无 http(s) 链接条目不显示滑块壳（DESIGN-MOBILE v1 总规矩），只有正文态
                if (ready?.detail?.url != null) {
                    CapsuleSegments(
                        options = listOf("正文", "原文"),
                        selected = if (ready.viewingOriginal) 1 else 0,
                        onSelect = { index ->
                            val wantOriginal = index == 1
                            if (wantOriginal != ready.viewingOriginal) vm.toggleOriginal()
                        },
                    )
                }
            }
        },
    )
}

@Composable
private fun DetailContent(
    vm: AppViewModel,
    state: DetailState.Ready,
    bodyScroll: ScrollState,
    originalWebView: WebView?,
    backgroundColorArgb: Int,
    darkContent: Boolean,
) {
    val colors = LocalReaderColors.current
    val detail = state.detail
    val context = LocalContext.current
    // 「打开原链接」外跳失败的就地提示（来源行下方一行，应用内反馈）
    var openError by remember { mutableStateOf(false) }

    // 组件切换（2026-11-23 终版）：正文/原文两层**常驻组合**，zIndex+alpha 换层——
    // 不再 if/else 挂载卸载（每次重新 attach WebView 的一帧 Surface 重建就是闪源）；
    // 顶层吃掉触摸，隐藏层 alpha(0) 不参与绘制。无链接条目原文层缺席，正文独占。
    Box(Modifier.fillMaxSize()) {
        Column(
            modifier = Modifier
                .fillMaxSize()
                .zIndex(if (state.viewingOriginal) 0f else 1f)
                .then(if (state.viewingOriginal) Modifier.alpha(0f) else Modifier)
                .verticalScroll(bodyScroll)
                .padding(horizontal = 20.dp, vertical = 12.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
        // 顶部 16:9 头图（FR5.1 · 增补批）：本地 image 端点优先 / cover URL 兜底；
        // 无封面不占位、加载失败静默收起（不留空白占位）。
        DetailCover(detail = detail, connection = vm.connection)

        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(detail.title, fontSize = 19.sp, lineHeight = 26.sp, fontWeight = FontWeight.SemiBold, color = colors.T1)

            // 来源行（v1.2 修订 12，2026-11-24 用户裁决「标题下方一行来源」）：↗ + 域名，点了跳出 App。
            // 「打开原链接」不放顶栏也不放正文末尾（两处均被用户否决），全详情页只此一处。
            detail.url?.let { url ->
                SourceLink(url = url, onOpen = { openError = !openSource(context, url) })
            }
            if (openError) {
                Text(
                    "没有能打开这个链接的应用",
                    fontSize = 12.sp,
                    color = colors.Err,
                    modifier = Modifier.testTag("detail-open-error"),
                )
            }
        }

        // B 站内嵌播放（FR5.1）：仅 BV 形态内嵌；av/b23 形态无播放区（外跳走标题下来源行）
        val bvid = if (detail.type == "videoLink") bvidOf(detail.url) else null
        if (bvid != null) {
            BiliPlayer(bvid = bvid, backgroundColor = colors.Bg.toArgb(), darkContent = colors.isDark)
        }

        // v1.2 修订 3：meta 区三行重排（meta 行 / 描述 / 标签 / UP 主），日期并入 meta 行
        MetadataBlock(detail = detail)

        // 移动失败就地反馈（入口在顶栏 📁，成功经状态流即时刷新详情/列表/树）
        vm.moveError?.let { error ->
            Text(
                error.message ?: "移动失败",
                fontSize = 12.sp,
                color = colors.T2,
                modifier = Modifier.testTag("detail-move-error"),
            )
        }

        if (detail.note.isNotBlank()) {
            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                SectionLabel("笔记")
                Text(detail.note, fontSize = 14.5.sp, lineHeight = 21.sp, color = colors.T1)
            }
        }

        MarkdownBody(body = detail.body)

        Spacer(Modifier.height(24.dp))
        }

        // 原文层（常驻，FR6.1）：保活实例 + 主题底色 + 算法暗化；zIndex 顶层吃触摸。
        // 无链接条目且处于原文态时给文字提示（正文层 zIndex 之下不可见）。
        if (originalWebView != null) {
            // 裁剪到自身矩形（v1.2 修订 7，2026-11-23 真机实锤）：Compose 的 AndroidView
            // 持有者绘制**不带裁剪**，WebView（本机系统 WebView 75）会把底色清到整个裁剪区——
            // 裁剪区=整窗时顶栏/状态栏被底色盖住（实测底色带精确止于 WebView 上缘 y=300）。
            // clip 把裁剪区收敛到自身矩形。alpha 在 layer 块内读态：修饰链恒定，切换只改
            // 图层属性（不动节点链）。zIndex 随态换层是为触摸归属（隐藏的 WebView 不得吃触摸）。
            val viewingOriginal = state.viewingOriginal
            OriginalWebView(
                webView = originalWebView,
                modifier = Modifier
                    .fillMaxSize()
                    .zIndex(if (viewingOriginal) 1f else 0f)
                    .graphicsLayer {
                        clip = true
                        shape = RectangleShape
                        alpha = if (viewingOriginal) 1f else 0f
                    },
                backgroundColor = backgroundColorArgb,
                darkContent = darkContent,
            )
        } else if (state.viewingOriginal) {
            Box(
                Modifier.fillMaxSize().zIndex(1f),
                contentAlignment = Alignment.Center,
            ) {
                Text("此条目没有原链接", fontSize = 13.sp, color = colors.T2)
            }
        }
    }
}

/** 来源行：↗ + 站点域名，点了跳出 App 打开原链接（视频走 B 站 App 深链）。clip 先于 clickable。 */
@Composable
private fun SourceLink(url: String, onOpen: () -> Unit) {
    val colors = LocalReaderColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .clip(RoundedCornerShape(8.dp))
            .clickable(onClick = onOpen)
            .padding(vertical = 2.dp)
            .testTag("detail-source-link"),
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

/** 「打开原链接」：先试外跳地址（B 站 BV 视频 = App 深链），无接收方退回网页地址。 */
private fun openSource(context: Context, url: String): Boolean {
    val target = externalOpenUri(url)
    return openExternal(context, target) || (target != url && openExternal(context, url))
}

/** 外部打开链接（默认浏览器 / 声明了该域名的 App）；无接收方不抛异常，返回 false 就地提示。 */
private fun openExternal(context: Context, uri: String): Boolean = runCatching {
    context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(uri)))
    true
}.getOrDefault(false)

/** 详情头图（FR5.1）：图源优先级对齐 Mac 端 PreviewSource（本地 image > cover）；画法是共用的 [DetailCoverImage]（修订 15） */
@Composable
private fun DetailCover(detail: ItemDetail, connection: ConnectionPayload?) {
    val model: Any? = when {
        detail.hasImage && connection != null ->
            "http://${connection.host}:${connection.port}/api/v1/images/${detail.id}?kind=cover"
        detail.cover != null -> detail.cover
        else -> null
    }
    DetailCoverImage(model)
}

/** 移动目录选择 sheet（FR3.1/FR3.2）：目录树来自 AppViewModel.treeState——
 *  未加载/失败就地给重试，不静默；选中即提交移动（_inbox 是真实目录，同样可移入）。 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun MoveSheet(
    vm: AppViewModel,
    detail: ItemDetail,
    onDismiss: () -> Unit,
) {
    val colors = LocalReaderColors.current
    ModalBottomSheet(onDismissRequest = onDismiss) {
        Column(modifier = Modifier.padding(bottom = 24.dp)) {
            Text(
                "移动到…",
                fontSize = 16.sp,
                fontWeight = FontWeight.SemiBold,
                color = colors.T1,
                modifier = Modifier.padding(horizontal = 20.dp, vertical = 8.dp),
            )
            when (val tree = vm.treeState) {
                is TreeState.Ready -> DirectoryPickerList(
                    nodes = tree.nodes,
                    selectedPath = null,
                    onSelect = { path ->
                        onDismiss()
                        vm.moveTo(detail.id, path ?: "_inbox")
                    },
                    modifier = Modifier
                        .fillMaxWidth()
                        .heightIn(max = 420.dp),
                )
                is TreeState.Loading -> Box(
                    Modifier.fillMaxWidth().padding(vertical = 40.dp),
                    contentAlignment = Alignment.Center,
                ) {
                    CircularProgressIndicator(color = colors.Tint)
                }
                is TreeState.Failed -> Column(
                    Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 24.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    Text(
                        tree.error.message ?: "目录加载失败",
                        fontSize = 13.sp,
                        color = colors.T2,
                        textAlign = androidx.compose.ui.text.style.TextAlign.Center,
                    )
                    GhostButton(text = "重试", onClick = vm::loadTree)
                }
            }
        }
    }
}

/**
 * 元数据区（FR2.2 · v1.2 修订 3，按线稿帧1 重排）：
 * meta 行 = [类型签][状态签·LED][时长签] ←weight→ 日期（11sp T3 右对齐）；
 * 次行 = 描述（13sp T2）；三行 = 标签（描边签可换行）；UP 主行仅视频条目。
 * 不做星标/状态操作（范围外）。
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun MetadataBlock(detail: ItemDetail) {
    val colors = LocalReaderColors.current
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            Tag(typeTitle(detail.type))
            detail.status?.let { status -> StatusTag(statusTitle(status), ledColorOf(colors, status)) }
            detail.duration?.let { duration -> Tag(formatDuration(duration)) }
            Spacer(Modifier.weight(1f))
            Text(formatDate(detail.created), fontSize = 11.sp, color = colors.T3)
        }
        detail.description?.let { description ->
            Text(description, fontSize = 13.sp, lineHeight = 19.sp, color = colors.T2)
        }
        if (detail.tags.isNotEmpty()) {
            FlowRow(
                horizontalArrangement = Arrangement.spacedBy(6.dp),
                verticalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                detail.tags.forEach { Tag(it) }
            }
        }
        if (detail.type == "videoLink") {
            detail.author?.let { author ->
                Text("UP 主：$author", fontSize = 12.sp, color = colors.T2)
            }
        }
    }
}

/** 状态签 = 描边小签 + 6dp LED 点（v1.2 修订 3：状态色只做小点级点缀）。 */
@Composable
private fun StatusTag(text: String, led: Color) {
    val colors = LocalReaderColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .border(1.dp, colors.Border, RoundedCornerShape(7.dp))
            .padding(horizontal = 6.dp, vertical = 1.dp),
    ) {
        Box(Modifier.size(6.dp).background(led, RoundedCornerShape(50)))
        Spacer(Modifier.width(4.dp))
        Text(text, fontSize = 10.5.sp, color = colors.T2)
    }
}

/** 状态 → LED 色（纯函数，v1.2 修订 3 令牌：想试/已装/在用/放弃） */
private fun ledColorOf(colors: ReaderColors, raw: String): Color = when (raw) {
    "wants" -> colors.LedWants
    "tried" -> colors.LedTried
    "using" -> colors.LedUsing
    "abandoned" -> colors.LedAbandoned
    else -> colors.T3
}

@Composable
private fun SectionLabel(title: String) {
    Text(title, fontSize = 11.sp, color = LocalReaderColors.current.T3)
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

// v1.2 修订 3：日期并入 meta 行右对齐（yyyy-MM-dd，去掉「收藏于 HH:mm」前缀口径）
private val dateFormatter = DateTimeFormatter.ofPattern("yyyy-MM-dd")

private fun formatDate(epochSeconds: Long): String =
    Instant.ofEpochSecond(epochSeconds).atZone(ZoneId.systemDefault()).format(dateFormatter)

private fun formatDuration(seconds: Int): String {
    val h = seconds / 3600
    val m = (seconds / 60) % 60
    val s = seconds % 60
    return if (h > 0) "%d:%02d:%02d".format(h, m, s) else "%02d:%02d".format(m, s)
}
