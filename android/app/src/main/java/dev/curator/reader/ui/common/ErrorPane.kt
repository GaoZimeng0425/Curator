package dev.curator.reader.ui.common

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.CloudOff
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.curator.reader.data.LibraryError
import dev.curator.reader.ui.theme.LocalReaderColors

/**
 * 错误态（FR7.2/NFR3）：明确错误信息 + 重试 + 改配置入口——无缓存内容兜底
 * （用户裁决不需要离线副本，不可达就是错误态）。
 * Grok 风刻度：错误图标 T3 收敛（状态色只做小点级点缀），主按钮浅底黑字。
 */
@Composable
fun ErrorPane(
    error: LibraryError,
    onRetry: () -> Unit,
    onChangeConnection: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val colors = LocalReaderColors.current
    Column(
        modifier = modifier
            .fillMaxSize()
            .padding(24.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(12.dp, Alignment.CenterVertically),
    ) {
        Icon(
            Icons.Outlined.CloudOff,
            contentDescription = null,
            tint = colors.T3,
        )
        Text(
            error.message ?: "连接失败",
            fontSize = 14.5.sp,
            color = colors.T1,
            textAlign = TextAlign.Center,
        )
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            PrimaryButton(text = "重试", onClick = onRetry)
            GhostButton(text = "改配置", onClick = onChangeConnection)
        }
    }
}
