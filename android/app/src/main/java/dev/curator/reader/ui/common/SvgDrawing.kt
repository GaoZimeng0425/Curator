package dev.curator.reader.ui.common

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.graphics.drawable.BitmapDrawable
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
import coil.size.isOriginal
import com.caverock.androidsvg.SVG
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.runInterruptible
import okio.BufferedSource
import okio.ByteString.Companion.toByteString

/** 嵌着的位图加起来最多这么多像素：AndroidSVG 按原尺寸整张解开，不缩 */
private const val MAX_EMBEDDED_PIXELS = 4096L * 4096L

/** 一张最多画这么久，到了由 [DrawingWatch] 停下来。正常的不到 1 秒 */
private const val DRAW_LIMIT_MS = 10_000L

/**
 * 画的时候每层元素递归几次，普通线程的栈不够宽裕，单独起一条。
 * AndroidSVG 有两处能很久不碰画布（层层套的 clip-path、宽是 0 的图案），[DrawingWatch] 停不住，
 * 所以外面再等一道，多给 2 秒。
 */
private val drawings = TimeBoxed("draw-svg", limitMs = DRAW_LIMIT_MS + 2_000, stackBytes = 16L shl 20)

private val svgDecoders = SvgDecoder.Factory()

internal fun isSvg(result: SourceResult, options: Options, imageLoader: ImageLoader): Boolean =
    svgDecoders.create(result, options, imageLoader) != null

/** 列表缩略图、封面这些不筛大小的地方用；详情里的图走 [PictureDecoder] */
internal object SvgPictures : Decoder.Factory {
    override fun create(result: SourceResult, options: Options, imageLoader: ImageLoader): Decoder? =
        if (isSvg(result, options, imageLoader)) SvgDrawing(result.source, options) else null
}

/**
 * 画一张网上来的 SVG：先用 [readSvg] 看一遍，再交给 AndroidSVG，画的时候 [DrawingWatch] 在旁边看着。
 * 解不开的、过大的、画不完的报 [NotPictureException]；没取回来的照原样抛 IOException，界面上还能重试。
 */
internal class SvgDrawing(
    private val source: ImageSource,
    private val options: Options,
    private val accepts: (SvgSize) -> Boolean = { true },
) : Decoder {
    override suspend fun decode(): DecodeResult {
        val bytes = runInterruptible { source.source().readAtMost(MAX_SVG_BYTES.toLong()) }
            ?: throw NotPictureException("SVG 超过 $MAX_SVG_BYTES 字节")
        return try {
            // 按内容记，同一张图换个尺寸、换个地方再要，都认得出是画不完的那张
            drawings.run(bytes.toByteString().sha256()) { draw(bytes) }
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
        val svg = readSvg(bytes) ?: throw NotPictureException("SVG 读不懂或太大")
        if (!accepts(svg.size)) throw NotPictureException("SVG 太小：${svg.size}")
        if (svg.embeddedBase64.sumOf(::pixelsIn) > MAX_EMBEDDED_PIXELS) throw NotPictureException("SVG 里嵌的位图太大")
        val bitmap = render(svg)
        return DecodeResult(BitmapDrawable(options.context.resources, bitmap), isSampled = true)
    }

    private fun render(svg: SvgFile): Bitmap {
        val deadline = System.nanoTime() + DRAW_LIMIT_MS * 1_000_000
        val isTimeUp = { System.nanoTime() > deadline }
        // 默认会展开文件里自定义的实体，几行就能膨胀到几 GB
        SVG.setInternalEntitiesEnabled(false)
        val picture = SVG.getFromInputStream(svg.bytes.inputStream()).apply {
            setDocumentWidth("100%")
            setDocumentHeight("100%")
        }
        // 先在一个像素上空画一遍，数出同时开几张图层，才知道画多大放得下
        val layers = picture.drawOn(Bitmap.createBitmap(1, 1, Bitmap.Config.ARGB_8888), svg.canvasWidth, svg.canvasHeight, isTimeUp)
        val maxEdge = maxEdgeFor(svg.canvasWidth, svg.canvasHeight, layers)
            ?: throw NotPictureException("SVG 同时开着 $layers 张图层，放不下")
        val (width, height) = targetFor(svg, maxEdge)
        return Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
            .also { picture.drawOn(it, width.toDouble(), height.toDouble(), isTimeUp) }
    }

    /** 画一遍，返回最多的时候同时开着几张图层 */
    private fun SVG.drawOn(bitmap: Bitmap, width: Double, height: Double, isTimeUp: () -> Boolean): Int {
        val watch = DrawingWatch(bitmap.width.toLong() * bitmap.height, isTimeUp)
        renderToCanvas(WatchedCanvas(bitmap, watch), RectF(0f, 0f, width.toFloat(), height.toFloat()))
        return watch.mostLayers
    }

    private fun targetFor(svg: SvgFile, maxEdge: Int): Pair<Int, Int> {
        val asked = if (options.size.isOriginal) null else options.size
        return drawSize(
            width = svg.canvasWidth,
            height = svg.canvasHeight,
            targetWidth = asked?.width.pixelsOr(if (asked == null) svg.canvasWidth else Double.MAX_VALUE),
            targetHeight = asked?.height.pixelsOr(if (asked == null) svg.canvasHeight else Double.MAX_VALUE),
            fill = options.scale == Scale.FILL,
            maxEdge = maxEdge,
        )
    }
}

/** 每动一下都先问 [watch]。AndroidSVG 1.4 只用到这几种画法，每个元素画完都要 restore 一次 */
private class WatchedCanvas(bitmap: Bitmap, private val watch: DrawingWatch) : Canvas(bitmap) {
    override fun save(): Int {
        watch.step(saveCount)
        return super.save()
    }

    override fun restore() {
        watch.step(saveCount)
        super.restore()
    }

    @Deprecated("AndroidSVG 用的是带 saveFlags 的老写法")
    override fun saveLayer(bounds: RectF?, paint: Paint?, saveFlags: Int): Int {
        watch.openLayer(saveCount)
        @Suppress("DEPRECATION")
        return super.saveLayer(bounds, paint, saveFlags)
    }

    @Deprecated("AndroidSVG 用的是带 saveFlags 的老写法")
    override fun saveLayerAlpha(bounds: RectF?, alpha: Int, saveFlags: Int): Int {
        watch.openLayer(saveCount)
        @Suppress("DEPRECATION")
        return super.saveLayerAlpha(bounds, alpha, saveFlags)
    }

    override fun drawPath(path: Path, paint: Paint) {
        watch.step(saveCount)
        super.drawPath(path, paint)
    }

    override fun drawText(text: String, x: Float, y: Float, paint: Paint) {
        watch.step(saveCount)
        super.drawText(text, x, y, paint)
    }

    override fun drawTextOnPath(text: String, path: Path, hOffset: Float, vOffset: Float, paint: Paint) {
        watch.step(saveCount)
        super.drawTextOnPath(text, path, hOffset, vOffset, paint)
    }

    override fun drawBitmap(bitmap: Bitmap, left: Float, top: Float, paint: Paint?) {
        watch.step(saveCount)
        super.drawBitmap(bitmap, left, top, paint)
    }
}

private fun Dimension?.pixelsOr(other: Double): Double = (this as? Dimension.Pixels)?.px?.toDouble() ?: other

/** 比 [limit] 长的返回 null，不把整个文件读进来 */
private fun BufferedSource.readAtMost(limit: Long): ByteArray? = if (request(limit + 1)) null else readByteArray()

/** 一段 base64 解开是多少像素的位图；字体这些不是位图的、写坏了的算 0，AndroidSVG 也不会画 */
private fun pixelsIn(base64: String): Long {
    val image = Base64.decode(base64, Base64.DEFAULT)
    val size = BitmapFactory.Options().apply { inJustDecodeBounds = true }
    BitmapFactory.decodeByteArray(image, 0, image.size, size)
    return maxOf(size.outWidth, 0).toLong() * maxOf(size.outHeight, 0)
}
