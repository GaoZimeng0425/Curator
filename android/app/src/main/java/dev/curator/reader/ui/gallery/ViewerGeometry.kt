package dev.curator.reader.ui.gallery

import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.geometry.lerp
import androidx.compose.ui.util.lerp
import kotlin.math.abs

// 大图页的几何。坐标是窗口像素，原点在左上角；全是纯函数。

private const val MIN_ZOOM = 1f
private const val MAX_ZOOM = 6f

/** 双击至少放大到这么多倍 */
private const val MIN_FILL_ZOOM = 2f

/** 不到这么多倍当没放大：手指很难正好捏回 1 倍 */
private const val ZOOMED = 1.02f

/** 图怎么摆 */
data class Placement(
    val center: Offset,
    /** 以刚好放得下为 1 倍 */
    val scale: Float = 1f,
    /** 左右各裁掉宽的几成、上下各裁掉高的几成；图条里的图是裁切填满的 */
    val crop: Offset = Offset.Zero,
    /** 圆角，按放大之前的像素算 */
    val corner: Float = 0f,
) {
    val isZoomed: Boolean get() = scale > ZOOMED
}

fun lerp(from: Placement, to: Placement, fraction: Float): Placement = Placement(
    center = lerp(from.center, to.center, fraction),
    scale = lerp(from.scale, to.scale, fraction),
    crop = lerp(from.crop, to.crop, fraction),
    corner = lerp(from.corner, to.corner, fraction),
)

/**
 * 没放大时图放在哪块：让开上下的控件。窗口很矮（手机横过来）时让开就剩不下多少，
 * 改用整个窗口，控件叠在图上。
 */
fun stageArea(window: Size, top: Float, bottom: Float, minHeight: Float): Rect =
    if (window.height - top - bottom < minHeight) {
        Rect(Offset.Zero, window)
    } else {
        Rect(0f, top, window.width, window.height - bottom)
    }

/** 一张宽高比为 [ratio] 的图，在 [window] 这么大的窗口里、[area] 这块地方的摆法 */
data class Stage(val window: Size, val area: Rect, val ratio: Float) {
    /** 1 倍时的大小：在 [area] 里刚好放得下 */
    val fitted: Size = minOf(area.width, area.height * ratio).let { Size(it, it / ratio) }

    /** 没放大时的摆法 */
    val rest = Placement(area.center)

    /** 双指：图上 [centroid] 那一点跟着手指走，倍数夹在 1 到 6 之间 */
    fun transformed(from: Placement, centroid: Offset, pan: Offset, zoom: Float): Placement {
        val scale = (from.scale * zoom).coerceIn(MIN_ZOOM, MAX_ZOOM)
        val center = centroid + pan + (from.center - centroid) * (scale / from.scale)
        return Placement(
            center = Offset(
                bounded(center.x, fitted.width * scale, window.width, rest.center.x),
                bounded(center.y, fitted.height * scale, window.height, rest.center.y),
            ),
            scale = scale,
        )
    }

    /** 双击：没放大就以 [at] 为中心放大到铺满窗口，放大了就复原 */
    fun toggled(from: Placement, at: Offset): Placement {
        if (from.isZoomed) return rest
        val fill = maxOf(window.width / fitted.width, window.height / fitted.height)
        return transformed(from, at, Offset.Zero, fill.coerceIn(MIN_FILL_ZOOM, MAX_ZOOM) / from.scale)
    }

    /** 没放大时往下或往上拖了 [drag]：图跟手，越远越小 */
    fun dragged(drag: Offset, density: Float): Placement =
        Placement(rest.center + drag, scale = 1f - (abs(drag.y) / density).coerceAtMost(400f) / 1100f)

    /** 正好盖住 [spot]：铺满它，多出来的裁掉 */
    fun over(spot: ImageSpot): Placement {
        val scale = maxOf(spot.bounds.width / fitted.width, spot.bounds.height / fitted.height)
        return Placement(
            center = spot.bounds.center,
            scale = scale,
            crop = Offset(
                (1f - spot.bounds.width / (fitted.width * scale)) / 2f,
                (1f - spot.bounds.height / (fitted.height * scale)) / 2f,
            ),
            corner = spot.corner / scale,
        )
    }
}

/** 一个方向上图的中心能在哪：比窗口小就停在原位（不伸出窗口），比窗口大就拖到边为止 */
private fun bounded(center: Float, size: Float, window: Float, rest: Float): Float {
    val near = size / 2f
    val far = window - size / 2f
    return if (size <= window) rest.coerceIn(near, far) else center.coerceIn(far, near)
}

// MARK: 拖动收回（距离是 dp，速度是 dp/秒）

/** 拖出去这么远时黑底有多黑 */
fun backdropAt(drag: Float): Float = (1f - abs(drag) / 320f).coerceIn(0.15f, 1f)

/** 松手时收不收回：拖得够远，或者顺着拖的方向甩了一下。往回甩是反悔 */
fun isDismissed(drag: Float, velocity: Float): Boolean =
    if (drag * velocity < 0 && abs(velocity) > 600f) false else abs(drag) > 90f || abs(velocity) > 600f
