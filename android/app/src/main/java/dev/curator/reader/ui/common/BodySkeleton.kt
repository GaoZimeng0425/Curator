package dev.curator.reader.ui.common

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import dev.curator.reader.ui.theme.LocalReaderColors
import kotlinx.coroutines.delay

/**
 * 正文形骨架（2026-12-26 用户：「detail 页面的 loading 不对, 应该是骨架屏」）：详情、Wiki 页、原文页还没来时
 * 占着正文的位置，同 Mac 端 ArticleSkeletonView。静态色块、不加闪动，与列表骨架一致；
 * 晚一点才出，解析很快的正文不会一闪。
 */
@Composable
fun BodySkeleton(modifier: Modifier = Modifier) {
    var visible by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) {
        delay(SPINNER_DELAY_MS)
        visible = true
    }
    Box(
        modifier = modifier
            .fillMaxWidth()
            .alpha(if (visible) 1f else 0f)
            .semantics { contentDescription = "正在加载正文" },
        contentAlignment = Alignment.TopCenter,
    ) {
        Column(
            modifier = Modifier.widthIn(max = DetailMaxWidth).fillMaxWidth(),
            verticalArrangement = Arrangement.spacedBy(24.dp),
        ) {
            repeat(3) { SkeletonParagraph() }
        }
    }
}

/** 一个小标题、三行满行、末行短一截 */
@Composable
private fun SkeletonParagraph() {
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        SkeletonLine(fraction = 0.45f, height = 14.dp)
        repeat(3) { SkeletonLine(fraction = 1f, height = 11.dp) }
        SkeletonLine(fraction = 0.6f, height = 11.dp)
    }
}

@Composable
private fun SkeletonLine(fraction: Float, height: Dp) {
    Box(
        Modifier
            .fillMaxWidth(fraction)
            .height(height)
            .clip(RoundedCornerShape(4.dp))
            .background(LocalReaderColors.current.Surf2),
    )
}
