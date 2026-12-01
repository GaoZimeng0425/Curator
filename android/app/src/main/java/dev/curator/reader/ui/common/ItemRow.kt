package dev.curator.reader.ui.common

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil.compose.AsyncImage
import dev.curator.reader.data.ConnectionPayload
import dev.curator.reader.data.ItemSummary
import dev.curator.reader.ui.theme.LocalReaderColors
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter

/**
 * 条目行卡片（FR2.1/FR4.1，herdr RowCard 同构）：Surf 底 16 圆角 + 外距 16/3 +
 * 内距 12/10；clip 先于 background/clickable（交互态裁形）。
 * 封面图源优先级对齐 Mac 端 PreviewSource：本地 image > cover。
 * v1.2 修订 4：取色经 LocalReaderColors（深/浅主题即时生效）。
 * 修订 15：selected = pad 双栏的列表里当前打开的那一条（抬升底 + 描边 + 标题加粗）；手机上不传。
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
    CardSurface(onClick = onClick, modifier = modifier, selected = selected) {
        // 选中态卡片底是 Surf2，没封面时的占位块换成 Surf，不然融进底里看不见
        ItemCover(item = item, connection = connection, placeholderBackground = if (selected) colors.Surf else colors.Surf2)
        Spacer(Modifier.width(13.dp))
        Column(modifier = Modifier.weight(1f)) {
            Text(
                item.title,
                fontSize = 14.5.sp,
                fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium,
                color = colors.T1,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
            )
            item.description?.let { description ->
                Spacer(Modifier.height(2.dp))
                Text(
                    description,
                    fontSize = 12.sp,
                    color = colors.T2,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                )
            }
            if (item.tags.isNotEmpty()) {
                Spacer(Modifier.height(6.dp))
                Row(verticalAlignment = Alignment.CenterVertically) {
                    item.tags.take(3).forEach { tag ->
                        Tag(tag)
                        Spacer(Modifier.width(6.dp))
                    }
                }
            }
        }
        Spacer(Modifier.width(8.dp))
        Text(
            formatDate(item.created),
            fontSize = 11.sp,
            color = colors.T3,
        )
    }
}

@Composable
private fun ItemCover(item: ItemSummary, connection: ConnectionPayload?, placeholderBackground: Color) {
    val colors = LocalReaderColors.current
    val model: Any? = when {
        item.hasImage && connection != null ->
            "http://${connection.host}:${connection.port}/api/v1/images/${item.id}?kind=cover"
        item.cover != null -> item.cover
        else -> null
    }
    Box(
        modifier = Modifier
            .clip(RoundedCornerShape(12.dp))
            .background(placeholderBackground)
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
            Text(item.type.take(1), fontSize = 15.sp, color = colors.T2)
        }
    }
}

private val dayFormatter = DateTimeFormatter.ofPattern("yyyy-MM-dd")

private fun formatDate(epochSeconds: Long): String =
    Instant.ofEpochSecond(epochSeconds).atZone(ZoneId.systemDefault()).format(dayFormatter)
