package dev.curator.reader.ui.detail

import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.ScrollState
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
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.ArrowOutward
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.halilibo.richtext.markdown.BasicMarkdown
import com.halilibo.richtext.ui.material3.RichText
import dev.curator.reader.data.ConnectionPayload
import dev.curator.reader.data.ItemDetail
import dev.curator.reader.data.SourceItemDto
import dev.curator.reader.ui.common.DetailMaxWidth
import dev.curator.reader.ui.common.LoadingSpinner
import dev.curator.reader.ui.common.Tag
import dev.curator.reader.ui.common.fadingEdges
import dev.curator.reader.ui.gallery.DetailPictures
import dev.curator.reader.ui.gallery.LocalGallery
import dev.curator.reader.ui.gallery.PictureRow
import dev.curator.reader.ui.gallery.galleryOf
import dev.curator.reader.ui.gallery.placeOf
import dev.curator.reader.ui.gallery.rememberGalleryHome
import dev.curator.reader.ui.theme.LocalReaderColors
import dev.curator.reader.ui.theme.ReaderColors
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.ExperimentalCoroutinesApi

/*
 * 详情正文（2026-12-01：库详情与来源详情合成同一段代码）。
 * 此前两边各写各的，已经长得不一样（作者为空时一边整行不显示、另一边出一个空的「UP 主：」；
 * 时长 0 一边显示 00:00、一边不显示；来源详情没有播放区）。用户定过「同一个组件就得是同一段代码」，
 * Mac 端来源预览用的就是库详情同一个组件——手机端照此：两边只在顶栏动作（移动 / 收藏）与
 * 就地反馈的内容上不同，正文一律走 [DetailBody]。
 */

/** 详情正文要画的东西（纯数据；库条目与来源条目各有一个映射，见 [detailFactsOf]） */
data class DetailFacts(
    val title: String,
    /** 原链接；只有 http(s) 才出来源行（浏览器内部页跳不出去） */
    val url: String?,
    /** 封面：本地图片端点 / 远程地址；排在图条的第一张 */
    val coverModel: String?,
    /** 类型签文案 */
    val typeTitle: String,
    /** 状态原值（wants / tried / using / abandoned）；来源条目没有 */
    val status: String?,
    /** 时长秒数；0 / 负 / 缺省不出签 */
    val duration: Int?,
    /** meta 行右端：库条目是收录日期，来源条目是来源标签 */
    val metaTrailing: String,
    val description: String?,
    val tags: List<String>,
    /** 作者 / UP 主；空白当没有 */
    val author: String?,
    val isVideo: Boolean,
    val note: String,
    val body: String,
)

/** 库条目 → 正文数据。封面优先本地 image（对齐 Mac 端 PreviewSource），没有再用远程封面 */
fun detailFactsOf(detail: ItemDetail, connection: ConnectionPayload?): DetailFacts = DetailFacts(
    title = detail.title,
    url = detail.url,
    coverModel = when {
        detail.hasImage && connection != null ->
            "http://${connection.host}:${connection.port}/api/v1/images/${detail.id}?kind=cover"
        else -> detail.cover
    },
    typeTitle = typeTitle(detail.type),
    status = detail.status,
    duration = detail.duration,
    metaTrailing = formatDate(detail.created),
    description = detail.description,
    tags = detail.tags,
    author = detail.author,
    isVideo = detail.type == "videoLink",
    note = detail.note,
    body = detail.body,
)

/** 来源条目 → 正文数据。清单只保存了元数据：没有标签、笔记、正文 */
fun detailFactsOf(item: SourceItemDto): DetailFacts = DetailFacts(
    title = item.title,
    url = item.url,
    coverModel = item.cover,
    typeTitle = if (item.isVideo) "视频" else "网址",
    status = null,
    duration = item.duration,
    metaTrailing = item.sourceTag,
    description = item.summary,
    tags = emptyList(),
    author = item.author,
    isVideo = item.isVideo,
    note = "",
    body = "",
)

/** 详情左右的留白；图条要伸出它，顶到屏幕边 */
private val PageMargin = 20.dp

/**
 * 详情正文：来源行 → 图条（封面和正文里的图）→ 就地反馈（[feedback]：库 = 移动失败，来源 = 收藏结果）
 * → B 站内嵌播放（BV 形态）→ meta 区 → 笔记 → markdown 正文（图换成一行小图）→ 底部 24dp。
 * 标题在顶栏单行展示，正文不再重复（2026-12-01）。
 * 整页的滚动 [scroll] 由调用方持有；大小、层叠经 [modifier] 给。
 */
@Composable
fun DetailBody(
    facts: DetailFacts,
    scroll: ScrollState,
    modifier: Modifier = Modifier,
    feedback: @Composable () -> Unit = {},
) {
    val colors = LocalReaderColors.current
    val context = LocalContext.current
    val content = parsedBody(facts)
    val pictures = shownPictures(facts, content)
    val home = rememberGalleryHome(pictures, scroll)
    // 「打开原链接」外跳失败的就地提示（来源行下方一行，应用内反馈）
    var openError by remember { mutableStateOf(false) }
    val link = facts.url?.takeIf { isWebLink(it) }

    Column(
        modifier = modifier
            .onGloballyPositioned { home.viewport = it }
            .fadingEdges()
            .verticalScroll(scroll)
            .padding(horizontal = PageMargin, vertical = 12.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        // 来源行（v1.2 修订 12：「打开原链接」= 顶栏标题下方一行 `↗ 域名`，全详情页只此一处；无链接时不留空槽）
        if (link != null || openError) {
            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                link?.let { url -> SourceLink(url = url, onOpen = { openError = !openSource(context, url) }) }
                if (openError) {
                    Text(
                        "没有能打开这个链接的应用",
                        fontSize = 12.sp,
                        color = colors.Err,
                        modifier = Modifier.testTag("detail-open-error"),
                    )
                }
            }
        }

        DetailPictures(pictures, home, margin = PageMargin)

        feedback()

        // B 站内嵌播放（FR5.1）：仅 BV 形态；没收藏的视频也能看（同 Mac 端来源预览）
        val bvid = if (facts.isVideo) bvidOf(facts.url) else null
        if (bvid != null) {
            BiliPlayer(bvid = bvid, backgroundColor = colors.Bg.toArgb(), darkContent = colors.isDark)
        }

        MetadataBlock(facts)

        if (facts.note.isNotBlank()) {
            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text("笔记", fontSize = 11.sp, color = colors.T3)
                Text(facts.note, fontSize = 14.5.sp, lineHeight = 21.sp, color = colors.T1)
            }
        }

        if (facts.body.isNotBlank()) {
            // 只有 markdown 正文封顶 760dp 并居中；图条、标题、meta 占满整栏（同 Mac，2026-12-01）
            Box(modifier = Modifier.fillMaxWidth(), contentAlignment = Alignment.TopCenter) {
                Box(modifier = Modifier.widthIn(max = DetailMaxWidth).fillMaxWidth()) {
                    if (content == null) BodyLoading() else BodySegments(content, pictures)
                }
            }
        }

        Spacer(Modifier.height(24.dp))
    }
}

/** 解析好的正文；还在后台线程解析时是 null，标题和 meta 先显示 */
@OptIn(ExperimentalCoroutinesApi::class)
@Composable
private fun parsedBody(facts: DetailFacts): BodyContent? {
    if (facts.body.isBlank()) return NoBody
    val bodies = LocalGallery.current.bodies
    val job: Deferred<BodyContent> = remember(bodies, facts.body, facts.url) { bodies.load(facts.body, facts.url) }
    // 解析过的第一帧就用上：旋转屏幕后正文高度立刻到位，滚动位置才接得住
    var content by remember(job) { mutableStateOf(if (job.isCompleted) job.getCompleted() else null) }
    LaunchedEffect(job) { content = job.await() }
    return content
}

private val NoBody = BodyContent(emptyList(), emptyList())

/** 图条里的图，徽章已经去掉。正文没解析完先不出：这时还不知道是一张还是一条，出早了会换一次样子 */
@Composable
private fun shownPictures(facts: DetailFacts, content: BodyContent?): List<BodyImage> {
    val ledger = LocalGallery.current.ledger
    val isDark = LocalReaderColors.current.isDark
    val pictures by remember(ledger, facts.coverModel, content, isDark) {
        val all = content?.let { galleryOf(facts.coverModel, it.images, isDark) }.orEmpty()
        derivedStateOf { ledger.keep(all, isDark) }
    }
    return pictures
}

@Composable
private fun BodyLoading() {
    Box(Modifier.fillMaxWidth().height(96.dp), contentAlignment = Alignment.Center) { LoadingSpinner() }
}

/** 文字照常排，每处图换成一行小图 */
@Composable
private fun BodySegments(content: BodyContent, pictures: List<BodyImage>) {
    val isDark = LocalReaderColors.current.isDark
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        content.segments.forEach { segment ->
            when (segment) {
                is BodySegment.Text -> RichText { BasicMarkdown(segment.document) }
                is BodySegment.Image -> content.placeOf(segment, pictures, isDark)?.let { PictureRow(pictures, it) }
            }
        }
    }
}

/**
 * meta 区（v1.2 修订 3）：meta 行 = [类型签][状态签·LED][时长签] ←weight→ 右端文字（11sp T3 右对齐）；
 * 次行 = 描述（13sp T2）；三行 = 标签（描边签可换行）；UP 主行仅视频、且有 UP 主时才出。
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun MetadataBlock(facts: DetailFacts) {
    val colors = LocalReaderColors.current
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            Tag(facts.typeTitle)
            facts.status?.let { status -> StatusTag(statusTitle(status), ledColorOf(colors, status)) }
            formatDurationLabel(facts.duration)?.let { Tag(it) }
            Text(
                facts.metaTrailing,
                fontSize = 11.sp,
                color = colors.T3,
                textAlign = TextAlign.End,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f),
            )
        }
        facts.description?.takeIf { it.isNotBlank() }?.let { description ->
            Text(description, fontSize = 13.sp, lineHeight = 19.sp, color = colors.T2)
        }
        if (facts.tags.isNotEmpty()) {
            FlowRow(
                horizontalArrangement = Arrangement.spacedBy(6.dp),
                verticalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                facts.tags.forEach { Tag(it) }
            }
        }
        uploaderLineOf(facts)?.let { Text(it, fontSize = 12.sp, color = colors.T2) }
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
        Icon(Icons.Outlined.ArrowOutward, contentDescription = null, tint = colors.T2, modifier = Modifier.size(14.dp))
        Spacer(Modifier.width(5.dp))
        Text(sourceHost(url) ?: "打开原链接", fontSize = 12.sp, color = colors.T2)
    }
}

// MARK: 外跳

/** 「打开原链接」：先试外跳地址（B 站 BV 视频 = App 深链），无接收方退回网页地址。 */
internal fun openSource(context: Context, url: String): Boolean {
    val target = externalOpenUri(url)
    return openExternal(context, target) || (target != url && openExternal(context, url))
}

/** 外部打开链接（默认浏览器 / 声明了该域名的 App）；无接收方不抛异常，返回 false 就地提示。 */
private fun openExternal(context: Context, uri: String): Boolean = runCatching {
    context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(uri)))
    true
}.getOrDefault(false)

// MARK: 展示格式化（纯函数，对齐 Mac 端文案口径）

/** 只有 http(s) 链接才出来源行（浏览器内部页 dia:// 之类跳不出去） */
fun isWebLink(url: String?): Boolean =
    url != null && (url.startsWith("http://") || url.startsWith("https://"))

/** UP 主行：只有视频、且 UP 主不是空白才出（此前库详情会出一个空的「UP 主：」） */
fun uploaderLineOf(facts: DetailFacts): String? =
    facts.author?.takeIf { facts.isVideo && it.isNotBlank() }?.let { "UP 主：$it" }

/** 时长签：h:mm:ss / mm:ss；0 / 负 / 缺省不出（Mac 端 durationLabel 口径） */
fun formatDurationLabel(seconds: Int?): String? {
    if (seconds == null || seconds <= 0) return null
    val h = seconds / 3600
    val m = (seconds / 60) % 60
    val s = seconds % 60
    return if (h > 0) "%d:%02d:%02d".format(h, m, s) else "%02d:%02d".format(m, s)
}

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

/** 状态 → LED 色（v1.2 修订 3 令牌：想试/已装/在用/放弃） */
private fun ledColorOf(colors: ReaderColors, raw: String): Color = when (raw) {
    "wants" -> colors.LedWants
    "tried" -> colors.LedTried
    "using" -> colors.LedUsing
    "abandoned" -> colors.LedAbandoned
    else -> colors.T3
}

// v1.2 修订 3：日期并入 meta 行右对齐（yyyy-MM-dd）
private val dateFormatter = DateTimeFormatter.ofPattern("yyyy-MM-dd")

private fun formatDate(epochSeconds: Long): String =
    Instant.ofEpochSecond(epochSeconds).atZone(ZoneId.systemDefault()).format(dateFormatter)
