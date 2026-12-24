package dev.curator.reader.ui.gallery

import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.animate
import androidx.compose.animation.core.tween
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.util.lerp

private val ViewerEasing = CubicBezierEasing(0.2f, 0f, 0f, 1f)
private const val FADE_MS = 200

/**
 * 大图页里会动的东西：看着的那张图怎么摆、黑底多黑。
 * 系统关了动画时，Compose 的动画一步到位，不会有位移。
 */
@Stable
class ViewerMotion(placement: Placement?, backdrop: Float) {
    /** null = 停在原位 */
    var placement by mutableStateOf(placement)
        private set
    var backdrop by mutableFloatStateOf(backdrop)
        private set

    /** 整页的透明度；只有收回时没有落点才用 */
    var alpha by mutableFloatStateOf(1f)
        private set

    val isZoomed: Boolean get() = placement?.isZoomed == true

    /** 每动一次加一；动画发现不是自己那一次了就不再写 */
    private var turn = 0

    /** 手指拖到哪就是哪，正在放的动画作废 */
    fun put(placement: Placement?, backdrop: Float = 1f) {
        turn++
        this.placement = placement
        this.backdrop = backdrop
    }

    /** 从现在的样子动到 [to]；[rest] 是原位 */
    suspend fun glide(rest: Placement, to: Placement, backdrop: Float, millis: Int) {
        val mine = ++turn
        val from = placement ?: rest
        val fromBackdrop = this.backdrop
        animate(0f, 1f, animationSpec = tween(millis, easing = ViewerEasing)) { fraction, _ ->
            if (turn == mine) {
                placement = lerp(from, to, fraction)
                this.backdrop = lerp(fromBackdrop, backdrop, fraction)
            }
        }
        if (turn == mine && to == rest) placement = null
    }

    suspend fun fadeOut() {
        animate(alpha, 0f, animationSpec = tween(FADE_MS)) { value, _ -> alpha = value }
    }
}
