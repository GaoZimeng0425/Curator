package dev.curator.reader.ui.common

import android.graphics.BitmapFactory
import coil.ImageLoader
import coil.decode.BitmapFactoryDecoder
import coil.decode.Decoder
import coil.fetch.SourceResult
import coil.request.Options
import java.io.FilterInputStream
import java.io.IOException
import java.io.InputStream
import okio.BufferedSource

/** 原图任一边小于它就是图标或徽章，不当图看 */
private const val MIN_PICTURE_PX = 48

/** 取回来的东西不能当图看 */
class NotPictureException(width: Int, height: Int) : Exception("不是能看的图：$width × $height")

/** 按原图尺寸判断。SVG、网页这类 BitmapFactory 解不了的，尺寸是 -1 × -1 */
internal fun isPicture(width: Int, height: Int): Boolean = minOf(width, height) >= MIN_PICTURE_PX

/**
 * 详情里的图用的解码器：解码前先看原图多大，徽章、图标、SVG 报 [NotPictureException]。
 * 光看地址认不全徽章（BodyUrls 里的名单不可能列全），这里是最后一道。
 */
internal object PictureDecoder : Decoder.Factory {
    private val bitmaps = BitmapFactoryDecoder.Factory()

    override fun create(result: SourceResult, options: Options, imageLoader: ImageLoader): Decoder {
        val decoder = bitmaps.create(result, options, imageLoader)
        return Decoder {
            requirePicture(result.source.source())
            decoder.decode()
        }
    }

    private fun requirePicture(source: BufferedSource) {
        val stream = WatchedStream(source.peek().inputStream())
        val size = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeStream(stream, null, size)
        stream.failure?.let { throw it }
        if (!isPicture(size.outWidth, size.outHeight)) throw NotPictureException(size.outWidth, size.outHeight)
    }
}

/** BitmapFactory 会吞掉读取中途的异常，断网就会被当成「不是图」去掉。记下来，由调用方重新抛 */
private class WatchedStream(source: InputStream) : FilterInputStream(source) {
    var failure: IOException? = null
        private set

    override fun read(): Int = watch { super.read() }

    override fun read(buffer: ByteArray, offset: Int, length: Int): Int = watch { super.read(buffer, offset, length) }

    private inline fun watch(read: () -> Int): Int = try {
        read()
    } catch (e: IOException) {
        failure = e
        throw e
    }
}
