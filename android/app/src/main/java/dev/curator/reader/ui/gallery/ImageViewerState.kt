package dev.curator.reader.ui.gallery

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.geometry.Rect
import dev.curator.reader.ui.detail.BodyImage

/** 图在窗口里的位置（像素）和圆角：大图从这里长出来，也落回这里 */
data class ImageSpot(val bounds: Rect, val corner: Float)

/** 大图收回时落到哪 */
fun interface ImageHome {
    /** 图条里那张的位置，不在屏上先滚过去；找不到返回 null */
    suspend fun find(key: String): ImageSpot?
}

/**
 * 大图页：开着哪几张、停在哪张。界面在 [ImageViewer]，盖在应用最外层。
 * 停在哪张记的是图的 url 而不是第几张：前面有图被去掉时，页码会变，看着的图不变。
 */
class ImageViewerState(private val ledger: ImageLedger) {
    private var all by mutableStateOf(emptyList<BodyImage>())

    /** 停在哪张；null = 没打开 */
    var currentKey by mutableStateOf<String?>(null)
        private set

    /** 从哪儿长出来；没打开时是 null */
    var origin: ImageSpot? = null
        private set

    /** 已经长到位。旋转屏幕会重建界面，靠它不再放一遍入场 */
    var isSettled by mutableStateOf(false)
        private set

    var isClosing by mutableStateOf(false)
        private set

    /** 由详情页的图条登记 */
    var home: ImageHome? = null

    val isOpen: Boolean get() = currentKey != null

    fun open(images: List<BodyImage>, key: String, from: ImageSpot) {
        if (isOpen || images.none { it.url == key }) return
        all = images
        origin = from
        isSettled = false
        isClosing = false
        currentKey = key
    }

    /** 开着时切深浅色，两张可能变成同一张，所以这里也要并 */
    fun images(isDark: Boolean): List<BodyImage> = ledger.keep(all.oncePerAddress(isDark), isDark)

    /** 停在 [images] 的第几张；停着的那张被并掉时，停在留下的同一张上 */
    fun page(isDark: Boolean): Int {
        val images = images(isDark)
        val address = all.firstOrNull { it.url == currentKey }?.address(isDark)
        val same = images.indexOfFirst { it.address(isDark) == address }
        return if (same >= 0) same else indexAfterDrop(currentKey, all, images)
    }

    /** 翻到第 [page] 张，超出两头就停在头上；返回实际停在第几张 */
    fun goTo(page: Int, isDark: Boolean): Int {
        val images = images(isDark)
        if (images.isEmpty()) return -1
        val target = page.coerceIn(images.indices)
        currentKey = images[target].url
        return target
    }

    /** 滑动翻页翻到了 [key] */
    fun show(key: String) {
        if (isOpen && !isClosing) currentKey = key
    }

    fun settle() {
        isSettled = true
    }

    fun close() {
        if (isOpen) isClosing = true
    }

    /** 收回的动画放完了 */
    fun finish() {
        currentKey = null
        origin = null
        all = emptyList()
        isSettled = false
        isClosing = false
    }
}
