package dev.curator.reader.ui.common

import kotlin.math.sqrt

// 画 SVG 时在旁边看着：图层占多少内存、套多深、画了多久。AndroidSVG 每动一次画布就来报一声（WatchedCanvas），
// 不用先读文件去猜它会怎么画。

/** 图层太多、要缩到长边比它还小才画得下的，不画 */
private const val MIN_EDGE_PX = 1024

/** 画布和同时开着的图层，加起来最多这么多像素（256MB） */
private const val MAX_SURFACE_PIXELS = 4.0 * MAX_EDGE_PX * MAX_EDGE_PX

/** 画布的 save 套得比它深就不画：正常的几十层，绕回自己的引用没有底 */
private const val MAX_SAVES = 1000

/**
 * 长边最多画到多少像素。同时开着的图层每张都和画布一样大，层数多就把画布缩小，总量不超过 [MAX_SURFACE_PIXELS]；
 * 缩过了头、看不清的返回 null。只看文件自己，不看要多大：不能小图画得出来、点开大图又说不是图。
 */
internal fun maxEdgeFor(width: Double, height: Double, layers: Int): Int? {
    val ratio = minOf(width, height) / maxOf(width, height)
    val edge = sqrt(MAX_SURFACE_PIXELS / (ratio * (1 + layers)))
    return if (edge < MIN_EDGE_PX) null else minOf(edge, MAX_EDGE_PX.toDouble()).toInt()
}

/** 看着画一遍，画布有 [canvasPixels] 个像素。各处的 saves 是画布此刻的 saveCount；[isTimeUp] 每一步都问 */
internal class DrawingWatch(private val canvasPixels: Long, private val isTimeUp: () -> Boolean) {
    /** 开着的图层各自是在 saveCount 为几的时候开的。退回到这个数，就是已经关了 */
    private val layers = ArrayDeque<Int>()

    /** 最多的时候同时开着几张 */
    var mostLayers = 0
        private set

    /** 要再开一张图层。空画时数出来的不作准：放大以后，AndroidSVG 可能多画出一些东西，所以真正画时也要拦 */
    fun openLayer(saves: Int) {
        step(saves)
        while (layers.isNotEmpty() && layers.last() >= saves) layers.removeLast()
        layers.addLast(saves)
        mostLayers = maxOf(mostLayers, layers.size)
        if (canvasPixels * (1.0 + layers.size) > MAX_SURFACE_PIXELS) throw NotPictureException("SVG 同时开着 ${layers.size} 张图层，放不下")
    }

    /** 要动一下画布 */
    fun step(saves: Int) {
        // 不要这张图了（翻走了、关掉了），也从这里停
        if (Thread.interrupted()) throw InterruptedException()
        if (saves > MAX_SAVES) throw NotPictureException("SVG 套得太深")
        if (isTimeUp()) throw NotPictureException("SVG 到时限还没画完")
    }
}
