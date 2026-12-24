package dev.curator.reader.ui.gallery

import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.calculateCentroid
import androidx.compose.foundation.gestures.calculatePan
import androidx.compose.foundation.gestures.calculateZoom
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.isSpecified
import androidx.compose.ui.input.pointer.PointerInputScope
import androidx.compose.ui.input.pointer.util.VelocityTracker
import androidx.compose.ui.input.pointer.util.addPointerInputChange
import kotlin.math.abs

/** 大图页接手势的一方。坐标、速度都是窗口像素 */
interface ViewerGestures {
    /** 正在翻页，或者开合的动画没放完：先不接 */
    val isBusy: Boolean
    val isZoomed: Boolean

    /** 双指缩放，或者放大后拖动 */
    fun transform(centroid: Offset, pan: Offset, zoom: Float)
    fun transformEnd()

    /** 没放大时上下拖，[offset] 从认出来那一刻算起 */
    fun drag(offset: Offset)
    fun dragEnd(offset: Offset, velocity: Float)
}

/** 一次手势归谁管 */
internal enum class Grip { Transform, Drag, Pager }

/** 还看不出来时返回 null。没放大时左右滑让给翻页 */
internal fun gripOf(fingers: Int, moved: Offset, slop: Float, isZoomed: Boolean, isBusy: Boolean): Grip? = when {
    fingers < 2 && moved.getDistance() <= slop -> null
    isBusy -> Grip.Pager
    fingers >= 2 || isZoomed -> Grip.Transform
    abs(moved.y) > abs(moved.x) -> Grip.Drag
    else -> Grip.Pager
}

/** 只管拖和捏；单击、双击由 detectTapGestures 认，这里接手后把事件吃掉，它就不会再算成点击 */
suspend fun PointerInputScope.detectViewerGestures(gestures: ViewerGestures) = awaitEachGesture {
    val down = awaitFirstDown(requireUnconsumed = false)
    val velocity = VelocityTracker().apply { addPointerInputChange(down) }
    var grip: Grip? = null
    var moved = Offset.Zero
    do {
        val event = awaitPointerEvent()
        val pan = event.calculatePan()
        event.changes.firstOrNull { it.id == down.id }?.let(velocity::addPointerInputChange)
        moved += pan
        if (grip == null) {
            grip = gripOf(event.changes.count { it.pressed }, moved, viewConfiguration.touchSlop, gestures.isZoomed, gestures.isBusy)
            if (grip == Grip.Drag) moved = Offset.Zero
        }
        if (grip == Grip.Transform) {
            val centroid = event.calculateCentroid(useCurrent = false)
            if (centroid.isSpecified) gestures.transform(centroid, pan, event.calculateZoom())
        }
        if (grip == Grip.Drag) gestures.drag(moved)
        if (grip == Grip.Transform || grip == Grip.Drag) event.changes.forEach { it.consume() }
    } while (event.changes.any { it.pressed })
    when (grip) {
        Grip.Transform -> gestures.transformEnd()
        Grip.Drag -> gestures.dragEnd(moved, velocity.calculateVelocity().y)
        Grip.Pager, null -> Unit
    }
}
