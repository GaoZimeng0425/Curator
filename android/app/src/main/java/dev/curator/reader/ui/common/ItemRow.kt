package dev.curator.reader.ui.common

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil.compose.AsyncImage
import dev.curator.reader.data.ConnectionPayload
import dev.curator.reader.data.ItemSummary
import dev.curator.reader.ui.theme.LocalReaderColors

/**
 * 条目索引行（2026-12-01：与 Mac 中栏同一套——用户：「应该和 mac 统一样式和布局, 比如中间卡片, 应该是左边日期」）：
 * 左：时间列（今天 / 昨天是钟点，更早是星期 / 月日，见 [cardDateLabel]）；中：标题（星标带小星）· 一行摘要 · 目录；
 * 右：封面缩略图 64×40。行与行紧挨、发丝线隔开；选中整行抬升（Surf2）。取代原来的圆角卡片。
 * 封面图源优先级对齐 Mac 端 PreviewSource：本地 image > cover。
 */
@Composable
fun ItemRow(
    item: ItemSummary,
    connection: ConnectionPayload?,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    selected: Boolean = false,
) {
    val colors = LocalReaderColors.current
    IndexRow(onClick = onClick, selected = selected, modifier = modifier, date = cardDateLabel(item.created)) {
        Column(modifier = Modifier.weight(1f)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    item.title,
                    fontSize = 14.5.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = colors.T1,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f, fill = false),
                )
                if (item.starred) {
                    Spacer(Modifier.width(4.dp))
                    Text("★", fontSize = 11.sp, color = colors.Warn)
                }
            }
            item.description?.takeIf { it.isNotBlank() }?.let { description ->
                Spacer(Modifier.height(2.dp))
                Text(description, fontSize = 12.5.sp, color = colors.T2, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
            directoryLabel(item.dir)?.let { dir ->
                Spacer(Modifier.height(2.dp))
                Text(
                    dir,
                    fontSize = 11.sp,
                    color = if (item.dir == "_inbox") colors.Tint else colors.T3,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
        Spacer(Modifier.width(12.dp))
        Thumbnail(item = item, connection = connection)
    }
}

/**
 * 索引行骨架（条目行与 Wiki 页行共用）：左时间列 40dp + 内容；整行可点、选中抬升；底部发丝线
 */
@Composable
fun IndexRow(
    onClick: () -> Unit,
    selected: Boolean,
    date: String,
    modifier: Modifier = Modifier,
    content: @Composable androidx.compose.foundation.layout.RowScope.() -> Unit,
) {
    val colors = LocalReaderColors.current
    Column(
        modifier = modifier
            .fillMaxWidth()
            .background(if (selected) colors.Surf2 else colors.Bg)
            .clickable(onClick = onClick),
    ) {
        Row(
            modifier = Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 10.dp),
            verticalAlignment = Alignment.Top,
        ) {
            Text(
                date,
                fontSize = 11.sp,
                color = if (selected) colors.T1 else colors.T3,
                maxLines = 1,
                modifier = Modifier.widthIn(min = 40.dp).padding(top = 2.dp, end = 12.dp),
            )
            content()
        }
        Box(
            Modifier
                .fillMaxWidth()
                .padding(start = 72.dp)
                .height(0.5.dp)
                .background(colors.Border),
        )
    }
}

/** 封面缩略图 64×40（同 Mac indexThumb）；没有图出类型首字 */
@Composable
private fun Thumbnail(item: ItemSummary, connection: ConnectionPayload?) {
    val colors = LocalReaderColors.current
    val model: Any? = when {
        item.hasImage && connection != null ->
            "http://${connection.host}:${connection.port}/api/v1/images/${item.id}?kind=cover"
        item.cover != null -> item.cover
        else -> null
    }
    val shape = RoundedCornerShape(6.dp)
    Box(
        modifier = Modifier
            .size(width = 64.dp, height = 40.dp)
            .clip(shape)
            .background(colors.Surf2)
            .border(0.5.dp, colors.Border, shape),
        contentAlignment = Alignment.Center,
    ) {
        if (model != null) {
            AsyncImage(
                model = model,
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier.size(width = 64.dp, height = 40.dp),
            )
        } else {
            Text(item.title.take(1).uppercase(), fontSize = 13.sp, color = colors.T3)
        }
    }
}
