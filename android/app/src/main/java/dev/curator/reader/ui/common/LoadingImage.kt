package dev.curator.reader.ui.common

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil.compose.AsyncImage
import coil.compose.AsyncImagePainter
import dev.curator.reader.ui.theme.LocalReaderColors
import kotlinx.coroutines.delay

/** 一张图加载到哪一步 */
sealed interface ImagePhase {
    data object Loading : ImagePhase

    /** [ratio] = 宽 / 高 */
    data class Loaded(val ratio: Float) : ImagePhase

    /** 没取回来，再试一次可能就好 */
    data object Failed : ImagePhase

    /** 取回来了，但是徽章、图标，或者解不开，见 [PictureDecoder]。再试也一样 */
    data object NotPicture : ImagePhase
}

internal fun failureOf(error: Throwable): ImagePhase =
    if (error is NotPictureException) ImagePhase.NotPicture else ImagePhase.Failed

/** 从缓存里取图用不了这么久；晚一点再出转圈，滑列表和翻页时就不会一闪一闪 */
internal const val SPINNER_DELAY_MS = 120L

/**
 * 带加载状态的图（2026-12-24）：加载中转圈，失败画 [failed]。封面、图条、小图、缩略图、大图都用它。
 * 占位的大小、底色、圆角由 [modifier] 给，三种状态下都不变。
 *
 * [model] 是图片地址或 ImageRequest。[attempt] 变大时，失败了的重新请求；已经出图的不受影响。
 */
@Composable
fun LoadingImage(
    model: Any,
    contentDescription: String?,
    modifier: Modifier = Modifier,
    contentScale: ContentScale = ContentScale.Crop,
    spinnerSize: Dp = 26.dp,
    spinnerColor: Color = LocalReaderColors.current.Tint,
    attempt: Int = 0,
    onPhase: (ImagePhase) -> Unit = {},
    failed: @Composable () -> Unit = {},
) {
    var phase by remember(model) { mutableStateOf<ImagePhase>(ImagePhase.Loading) }
    var round by remember(model) { mutableIntStateOf(0) }
    val report by rememberUpdatedState(onPhase)

    fun moveTo(next: ImagePhase) {
        if (next == phase) return
        phase = next
        report(next)
    }

    LaunchedEffect(attempt) {
        if (phase == ImagePhase.Failed) {
            moveTo(ImagePhase.Loading)
            round++
        }
    }

    Box(modifier, contentAlignment = Alignment.Center) {
        // 换一个 round 就是一次新请求
        key(round) {
            AsyncImage(
                model = model,
                contentDescription = contentDescription,
                contentScale = contentScale,
                modifier = Modifier.matchParentSize(),
                onState = { state ->
                    when (state) {
                        is AsyncImagePainter.State.Success -> {
                            val image = state.result.drawable
                            moveTo(ImagePhase.Loaded(image.intrinsicWidth.toFloat() / image.intrinsicHeight))
                        }
                        is AsyncImagePainter.State.Error -> moveTo(failureOf(state.result.throwable))
                        else -> Unit
                    }
                },
            )
        }
        when (phase) {
            ImagePhase.Loading -> LoadingSpinner(spinnerSize, spinnerColor)
            ImagePhase.Failed -> failed()
            else -> Unit
        }
    }
}

/** 图没加载出来时写在占位上；点击由外层接 */
@Composable
fun RetryHint(fontSize: TextUnit = 12.5.sp) {
    Text(
        "图没加载出来，点一下重试",
        fontSize = fontSize,
        lineHeight = fontSize * 1.45f,
        color = LocalReaderColors.current.T2,
        textAlign = TextAlign.Center,
        modifier = Modifier.padding(horizontal = 16.dp),
    )
}

/** 小块地方加载时的转圈：图、播放器、按钮 */
@Composable
fun LoadingSpinner(size: Dp = 26.dp, color: Color = LocalReaderColors.current.Tint) {
    var visible by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) {
        delay(SPINNER_DELAY_MS)
        visible = true
    }
    if (visible) {
        CircularProgressIndicator(
            modifier = Modifier.size(size),
            color = color,
            strokeWidth = if (size > 20.dp) 2.5.dp else 2.dp,
        )
    }
}
