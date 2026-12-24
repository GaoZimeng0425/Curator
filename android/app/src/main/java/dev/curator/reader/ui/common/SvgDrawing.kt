package dev.curator.reader.ui.common

import android.graphics.BitmapFactory
import android.util.Base64
import coil.ImageLoader
import coil.annotation.ExperimentalCoilApi
import coil.decode.DecodeResult
import coil.decode.Decoder
import coil.decode.ImageSource
import coil.decode.SvgDecoder
import coil.fetch.SourceResult
import coil.request.Options
import coil.size.Dimension
import coil.size.Scale
import coil.size.Size
import coil.size.isOriginal
import java.util.concurrent.ExecutionException
import java.util.concurrent.FutureTask
import java.util.concurrent.TimeUnit
import java.util.concurrent.TimeoutException
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.runInterruptible
import okio.Buffer
import okio.BufferedSource

/** 文件比它大就不画。嵌了字体和截图的 README 插图也就一两 MB */
private const val MAX_SVG_BYTES = 5L shl 20

/** 画出来的长边最多这么多像素，和大图页的解码上限一致：一张最多占 64MB */
private const val MAX_SVG_EDGE_PX = 4096

/** 嵌着的位图加起来最多这么多像素：AndroidSVG 按原尺寸整张解开，不缩 */
private const val MAX_EMBEDDED_PIXELS = 4096L * 4096L

/** 正常的不到 1 秒 */
private const val DRAW_LIMIT_SECONDS = 10L

/** 画的时候每层元素递归几次，普通线程的栈不够宽裕 */
private const val DRAW_STACK_BYTES = 16L shl 20

private val svgDecoders = SvgDecoder.Factory()

internal fun isSvg(result: SourceResult, options: Options, imageLoader: ImageLoader): Boolean =
    svgDecoders.create(result, options, imageLoader) != null

/** 列表缩略图、封面这些不筛大小的地方用；详情里的图走 [PictureDecoder] */
internal object SvgPictures : Decoder.Factory {
    override fun create(result: SourceResult, options: Options, imageLoader: ImageLoader): Decoder? =
        if (isSvg(result, options, imageLoader)) SvgDrawing(result.source, options) else null
}

/**
 * 画一张网上来的 SVG：先用 [readSvg] 看一遍，再交给 Coil 的 [SvgDecoder]。
 * 解不开的、过大的、画不完的报 [NotPictureException]；没取回来的照原样抛 IOException，界面上还能重试。
 */
internal class SvgDrawing(
    private val source: ImageSource,
    private val options: Options,
    private val accepts: (SvgSize) -> Boolean = { true },
) : Decoder {
    override suspend fun decode(): DecodeResult {
        val bytes = runInterruptible { source.source().readAtMost(MAX_SVG_BYTES) }
            ?: throw NotPictureException("SVG 超过 $MAX_SVG_BYTES 字节")
        return try {
            onOwnThread { draw(bytes) }
        } catch (e: CancellationException) {
            throw e
        } catch (e: NotPictureException) {
            throw e
        } catch (e: OutOfMemoryError) {
            // 内存紧张是一时的，留着重试
            throw e
        } catch (e: Throwable) {
            // 内容写坏时 AndroidSVG 什么都可能抛，包括 StackOverflowError；字节已经在手里，不会是断网
            throw NotPictureException("SVG 解不开", e)
        }
    }

    private fun draw(bytes: ByteArray): DecodeResult {
        val svg = readSvg(bytes) ?: throw NotPictureException("SVG 读不懂或画不完")
        if (!accepts(svg.size)) throw NotPictureException("SVG 太小：${svg.size}")
        if (svg.embedded.sumOf(::pixelsIn) > MAX_EMBEDDED_PIXELS) throw NotPictureException("SVG 里嵌的位图太大")
        turnOffEntities()
        val drawing = ImageSource(Buffer().write(svg.bytes), options.context)
        val sized = options.copy(size = targetFor(svg), scale = Scale.FIT)
        return runBlocking { SvgDecoder(drawing, sized).decode() }
    }

    private fun targetFor(svg: SvgFile): Size {
        val asked = if (options.size.isOriginal) null else options.size
        val (width, height) = drawSize(
            width = svg.canvasWidth,
            height = svg.canvasHeight,
            targetWidth = asked?.width.pixelsOr(if (asked == null) svg.canvasWidth else Double.MAX_VALUE),
            targetHeight = asked?.height.pixelsOr(if (asked == null) svg.canvasHeight else Double.MAX_VALUE),
            fill = options.scale == Scale.FILL,
            maxEdge = MAX_SVG_EDGE_PX,
        )
        return Size(width, height)
    }
}

private fun Dimension?.pixelsOr(other: Double): Double = (this as? Dimension.Pixels)?.px?.toDouble() ?: other

/** 比 [limit] 长的返回 null，不把整个文件读进来 */
private fun BufferedSource.readAtMost(limit: Long): ByteArray? = if (request(limit + 1)) null else readByteArray()

private fun pixelsIn(dataUrl: String): Long {
    val image = Base64.decode(dataUrl.substringAfter(','), Base64.DEFAULT)
    val size = BitmapFactory.Options().apply { inJustDecodeBounds = true }
    BitmapFactory.decodeByteArray(image, 0, image.size, size)
    return size.outWidth.toLong() * size.outHeight
}

/** 单独一条线程、有时限：画不完也不占着图片加载的线程，界面不会一直转圈 */
private suspend fun <T> onOwnThread(block: () -> T): T {
    val task = FutureTask(block)
    Thread(null, task, "draw-svg", DRAW_STACK_BYTES).apply { isDaemon = true }.start()
    return try {
        runInterruptible { task.get(DRAW_LIMIT_SECONDS, TimeUnit.SECONDS) }
    } catch (e: ExecutionException) {
        throw e.cause ?: e
    } catch (e: TimeoutException) {
        throw NotPictureException("SVG 画了 $DRAW_LIMIT_SECONDS 秒还没画完", e)
    } finally {
        task.cancel(true)
    }
}

/**
 * AndroidSVG 默认会展开文件里自定义的实体，几行就能膨胀到几 GB，这里关掉。
 * coil-svg 没有把 AndroidSVG 放进编译路径，只能按名字调；版本跟着 coil-svg 锁定。
 */
private fun turnOffEntities() {
    Class.forName("com.caverock.androidsvg.SVG")
        .getMethod("setInternalEntitiesEnabled", Boolean::class.javaPrimitiveType)
        .invoke(null, false)
}
