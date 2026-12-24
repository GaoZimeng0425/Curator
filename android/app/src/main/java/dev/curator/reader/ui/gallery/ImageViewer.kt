package dev.curator.reader.ui.gallery

import androidx.activity.compose.BackHandler
import androidx.activity.compose.LocalActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.PagerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Outline
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.view.WindowCompat
import dev.curator.reader.ui.common.ImagePhase
import dev.curator.reader.ui.common.RetryHint
import dev.curator.reader.ui.detail.BodyImage
import dev.curator.reader.ui.theme.DarkReaderColors
import dev.curator.reader.ui.theme.LocalReaderColors
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.filterNotNull
import kotlinx.coroutines.launch

private const val OPEN_MS = 300
private const val CLOSE_MS = 240
private const val ZOOM_MS = 280

/** 窗口再矮也要给图留这么高，不够就让控件叠在图上 */
private val MinStageHeight = 240.dp

/**
 * 大图页（2026-12-24）：盖在应用最外层，所以 Pad 双栏下也盖满整个窗口。
 * 开着哪张记在 [ImageViewerState]，旋转屏幕、切深浅色都停在同一张。
 */
@Composable
fun ImageViewer() {
    val viewer = LocalGallery.current.viewer
    if (!viewer.isOpen) return
    val isDark = LocalReaderColors.current.isDark
    // 图取应用当前主题的那张；这一页自己恒为黑底，控件用深色令牌
    CompositionLocalProvider(LocalReaderColors provides DarkReaderColors) {
        BoxWithConstraints(Modifier.fillMaxSize()) {
            OpenViewer(viewer, isDark, Size(constraints.maxWidth.toFloat(), constraints.maxHeight.toFloat()))
        }
    }
    BackHandler { viewer.close() }
    if (!viewer.isClosing) LightBarIcons(isDark)
}

@Composable
private fun OpenViewer(viewer: ImageViewerState, isDark: Boolean, window: Size) {
    val images = viewer.images(isDark)
    if (images.isEmpty()) {
        // 看着的都是徽章，全去掉了
        LaunchedEffect(viewer) { viewer.finish() }
        return
    }
    val ledger = LocalGallery.current.ledger
    val density = LocalDensity.current
    val scope = rememberCoroutineScope()
    val area = viewerArea(window, hasFilm = images.size > 1)
    fun stageOf(image: BodyImage) = Stage(window, area, ledger.ratio(image.address(isDark)) ?: PLACEHOLDER_RATIO)

    val page = viewer.page(isDark)
    val stage = stageOf(images[page])
    val count by rememberUpdatedState(images.size)
    val pager = remember { PagerState(page) { count } }
    val motion = remember {
        // 第一帧就摆在长出来的地方，不闪一下满屏
        val from = viewer.origin?.takeIf { !viewer.isSettled }
        ViewerMotion(from?.let(stage::over), backdrop = if (viewer.isSettled) 1f else 0f)
    }
    val hands = remember { PictureHands(viewer, motion, pager, scope, density.density) }
    SideEffect { hands.stage = stage }

    var isBare by remember { mutableStateOf(false) }
    val isZoomed by remember { derivedStateOf { motion.isZoomed } }
    // 放大后控件自己藏起来，复原或换一张就回来
    LaunchedEffect(viewer.currentKey, isZoomed) { isBare = isZoomed }
    val hasChrome by remember { derivedStateOf { !viewer.isClosing && !isBare && motion.backdrop > 0.97f } }

    LaunchedEffect(pager) {
        snapshotFlow { pager.targetKey() }.filterNotNull().collect(viewer::show)
    }
    OpenAndClose(viewer, motion, stage)

    Box(Modifier.fillMaxSize().graphicsLayer { alpha = motion.alpha }) {
        val black = LocalReaderColors.current.Bg
        Box(Modifier.fillMaxSize().graphicsLayer { alpha = motion.backdrop }.background(black))
        ViewerPages(pager, images, canSwipe = viewer.isSettled && !viewer.isClosing && !isZoomed) { image, index ->
            val pageStage = stageOf(image)
            ViewerPage(
                image = image,
                index = index,
                address = image.address(isDark),
                fitted = pageStage.fitted,
                placement = { motion.placement?.takeIf { image.url == viewer.currentKey } ?: pageStage.rest },
                hands = hands,
                onTap = { isBare = !isBare },
            )
        }
        ViewerChrome(
            isShown = hasChrome,
            images = images,
            page = page,
            isDark = isDark,
            film = rememberLazyListState(),
            onClose = viewer::close,
            onSelect = { index ->
                if (index != page) {
                    motion.put(null)
                    val target = viewer.goTo(index, isDark)
                    scope.launch { pager.animateScrollToPage(target) }
                }
            },
        )
    }
}

/** 从点的那张图长到大图；收回时落回图条里的那张，没有落点（图条不在了）就淡出 */
@Composable
private fun OpenAndClose(viewer: ImageViewerState, motion: ViewerMotion, stage: Stage) {
    LaunchedEffect(viewer.isClosing) {
        if (viewer.isClosing) {
            val spot = viewer.currentKey?.let { viewer.home?.find(it) }
            if (spot != null) motion.glide(stage.rest, stage.over(spot), 0f, CLOSE_MS) else motion.fadeOut()
            viewer.finish()
        } else if (!viewer.isSettled) {
            motion.glide(stage.rest, stage.rest, 1f, OPEN_MS)
            viewer.settle()
        }
    }
}

/** 左右翻页。只留当前和相邻两张，大图占内存 */
@Composable
private fun ViewerPages(
    pager: PagerState,
    images: List<BodyImage>,
    canSwipe: Boolean,
    page: @Composable (image: BodyImage, index: Int) -> Unit,
) {
    HorizontalPager(
        state = pager,
        modifier = Modifier.fillMaxSize(),
        key = { images.getOrNull(it)?.url ?: it },
        beyondViewportPageCount = 1,
        pageSpacing = 16.dp,
        userScrollEnabled = canSwipe,
    ) { index ->
        images.getOrNull(index)?.let { page(it, index) }
    }
}

/** 正要停在哪张。从排好的版面里取，图被去掉、页码变了也不会对错 */
private fun PagerState.targetKey(): String? =
    layoutInfo.visiblePagesInfo.firstOrNull { it.index == targetPage }?.key as? String

@Composable
private fun viewerArea(window: Size, hasFilm: Boolean) = with(LocalDensity.current) {
    val insets = WindowInsets.safeDrawing
    stageArea(
        window = window,
        top = insets.getTop(this) + ViewerTopHeight.toPx(),
        bottom = insets.getBottom(this) + viewerBottomHeight(hasFilm).toPx(),
        minHeight = MinStageHeight.toPx(),
    )
}

@Composable
private fun ViewerPage(
    image: BodyImage,
    index: Int,
    address: String,
    fitted: Size,
    placement: () -> Placement,
    hands: PictureHands,
    onTap: () -> Unit,
) {
    val ledger = LocalGallery.current.ledger
    var phase by remember(address) { mutableStateOf<ImagePhase>(ImagePhase.Loading) }
    val tap by rememberUpdatedState { if (phase == ImagePhase.Failed) ledger.retry(address) else onTap() }
    Box(
        Modifier
            .fillMaxSize()
            .pointerInput(hands) { detectViewerGestures(hands) }
            .pointerInput(hands) { detectTapGestures(onDoubleTap = hands::doubleTap, onTap = { tap() }) },
    ) {
        GalleryImage(
            request = rememberLargeRequest(address, image.shown),
            address = address,
            contentDescription = captionOf(image, index),
            modifier = Modifier
                .size(with(LocalDensity.current) { fitted.toDpSize() })
                .graphicsLayer {
                    val now = placement()
                    translationX = now.center.x - fitted.width / 2f
                    translationY = now.center.y - fitted.height / 2f
                    scaleX = now.scale
                    scaleY = now.scale
                    clip = now.crop != Offset.Zero || now.corner > 0f
                    shape = CropShape(now.crop, now.corner)
                },
            spinnerSize = 32.dp,
            spinnerColor = LocalReaderColors.current.T1,
            onPhase = { phase = it },
        ) { RetryHint(fontSize = 14.sp) }
    }
}

/** 四边各裁掉一点再加圆角：和图条里裁切填满的样子对得上 */
private data class CropShape(val crop: Offset, val corner: Float) : Shape {
    override fun createOutline(size: Size, layoutDirection: LayoutDirection, density: Density): Outline {
        val x = crop.x * size.width
        val y = crop.y * size.height
        return Outline.Rounded(RoundRect(x, y, size.width - x, size.height - y, CornerRadius(corner)))
    }
}

/** 手指在大图上做的事落到 [ViewerMotion] 上 */
private class PictureHands(
    private val viewer: ImageViewerState,
    private val motion: ViewerMotion,
    private val pager: PagerState,
    private val scope: CoroutineScope,
    private val density: Float,
) : ViewerGestures {
    lateinit var stage: Stage

    override val isBusy get() = !viewer.isSettled || viewer.isClosing || pager.isScrollInProgress
    override val isZoomed get() = motion.isZoomed

    override fun transform(centroid: Offset, pan: Offset, zoom: Float) =
        motion.put(stage.transformed(motion.placement ?: stage.rest, centroid, pan, zoom))

    override fun transformEnd() {
        if (!isZoomed) glideTo(stage.rest)
    }

    override fun drag(offset: Offset) = motion.put(stage.dragged(offset, density), backdropAt(offset.y / density))

    override fun dragEnd(offset: Offset, velocity: Float) {
        if (isDismissed(offset.y / density, velocity / density)) viewer.close() else glideTo(stage.rest)
    }

    fun doubleTap(at: Offset) {
        if (!isBusy) glideTo(stage.toggled(motion.placement ?: stage.rest, at))
    }

    private fun glideTo(to: Placement) {
        scope.launch { motion.glide(stage.rest, to, 1f, ZOOM_MS) }
    }
}

/** 黑底上状态栏和导航栏的图标换成浅色，收回时还原成应用主题的 */
@Composable
private fun LightBarIcons(isDark: Boolean) {
    val window = LocalActivity.current?.window ?: return
    val view = LocalView.current
    DisposableEffect(window, view, isDark) {
        val bars = WindowCompat.getInsetsController(window, view)
        bars.isAppearanceLightStatusBars = false
        bars.isAppearanceLightNavigationBars = false
        onDispose {
            bars.isAppearanceLightStatusBars = !isDark
            bars.isAppearanceLightNavigationBars = !isDark
        }
    }
}
