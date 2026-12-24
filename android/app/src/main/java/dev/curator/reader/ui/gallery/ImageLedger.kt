package dev.curator.reader.ui.gallery

import androidx.compose.runtime.mutableStateMapOf
import dev.curator.reader.ui.common.ImagePhase
import dev.curator.reader.ui.detail.BodyImage

/**
 * 图加载回来才知道的事，按地址记：多宽多高、是不是徽章、重试过几次。
 * 图条、正文小图行、大图页共用一份，所以一处去掉处处去掉，一处重试处处重来。
 */
class ImageLedger {
    private val ratios = mutableStateMapOf<String, Float>()
    private val dropped = mutableStateMapOf<String, Unit>()
    private val attempts = mutableStateMapOf<String, Int>()

    fun record(address: String, phase: ImagePhase) {
        when (phase) {
            // 几档缩小过的图算出来的比例差一点点；只认第一次的，免得图条跟着微微变宽
            is ImagePhase.Loaded -> if (address !in ratios) ratios[address] = phase.ratio
            ImagePhase.NotPicture -> dropped[address] = Unit
            ImagePhase.Loading, ImagePhase.Failed -> Unit
        }
    }

    /** 宽高比；还没加载出来是 null */
    fun ratio(address: String): Float? = ratios[address]

    fun attempt(address: String): Int = attempts[address] ?: 0

    fun retry(address: String) {
        attempts[address] = attempt(address) + 1
    }

    /** 去掉徽章之后还剩的。页码、「第 n 张图」、缩略图都按它算 */
    fun keep(images: List<BodyImage>, isDark: Boolean): List<BodyImage> =
        images.filterNot { it.address(isDark) in dropped }
}
