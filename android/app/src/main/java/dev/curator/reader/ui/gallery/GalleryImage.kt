package dev.curator.reader.ui.gallery

import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import coil.imageLoader
import coil.memory.MemoryCache
import coil.request.CachePolicy
import coil.request.ImageRequest
import coil.size.Scale
import dev.curator.reader.ui.common.ImagePhase
import dev.curator.reader.ui.common.LoadingImage
import dev.curator.reader.ui.common.PictureDecoder
import dev.curator.reader.ui.common.SHOWN_SIZE_PARAMETER
import dev.curator.reader.ui.common.ShownSize
import dev.curator.reader.ui.theme.LocalReaderColors

/** 大图解码到长边这么多像素：放大后截图里的字能看清，一张最多占 64MB 显存 */
private const val LARGE_EDGE_PX = 4096

/** 正文小图行和大图页缩略图共用一档，取两边里大的 */
private val ThumbSize = DpSize(72.dp, 52.dp)

private fun tileKey(address: String) = "tile:$address"

private fun thumbKey(address: String) = "thumb:$address"

/** 接在 [ImageLedger] 上的 [LoadingImage]：比例、徽章、重试次数都记到共用的那一份 */
@Composable
fun GalleryImage(
    request: ImageRequest,
    address: String,
    contentDescription: String?,
    modifier: Modifier = Modifier,
    spinnerSize: Dp = 26.dp,
    spinnerColor: Color = LocalReaderColors.current.Tint,
    onPhase: (ImagePhase) -> Unit = {},
    failed: @Composable () -> Unit = {},
) {
    val ledger = LocalGallery.current.ledger
    LoadingImage(
        model = request,
        contentDescription = contentDescription,
        modifier = modifier,
        spinnerSize = spinnerSize,
        spinnerColor = spinnerColor,
        attempt = ledger.attempt(address),
        onPhase = { phase ->
            ledger.record(address, phase)
            onPhase(phase)
        },
        failed = failed,
    )
}

/** 图条和单张图：解码到格子那么大 */
@Composable
fun rememberTileRequest(address: String, shown: ShownSize?): ImageRequest =
    rememberRequest(address, shown) { memoryCacheKey(tileKey(address)) }

@Composable
fun rememberThumbRequest(address: String, shown: ShownSize?): ImageRequest {
    val density = LocalDensity.current
    return rememberRequest(address, shown) {
        with(density) { size(ThumbSize.width.roundToPx(), ThumbSize.height.roundToPx()) }
        scale(Scale.FILL)
        memoryCacheKey(thumbKey(address))
    }
}

/** 大图不进内存缓存：翻走就放掉，内存里只有当前和相邻两张。加载好之前拿图条里那张垫着 */
@Composable
fun rememberLargeRequest(address: String, shown: ShownSize?): ImageRequest {
    val cache = LocalContext.current.imageLoader.memoryCache
    return rememberRequest(address, shown) {
        size(LARGE_EDGE_PX, LARGE_EDGE_PX)
        scale(Scale.FIT)
        memoryCachePolicy(CachePolicy.DISABLED)
        placeholderMemoryCacheKey(
            listOf(tileKey(address), thumbKey(address)).firstOrNull { cache?.get(MemoryCache.Key(it)) != null },
        )
    }
}

@Composable
private fun rememberRequest(
    address: String, shown: ShownSize?, configure: ImageRequest.Builder.() -> Unit,
): ImageRequest {
    val context = LocalContext.current
    return remember(context, address, shown) {
        ImageRequest.Builder(context)
            .data(address)
            .decoderFactory(PictureDecoder)
            .setParameter(SHOWN_SIZE_PARAMETER, shown, memoryCacheKey = null)
            .apply(configure)
            .build()
    }
}
