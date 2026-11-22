package dev.curator.reader.ui.detail

import android.annotation.SuppressLint
import android.webkit.WebChromeClient
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.viewinterop.AndroidView

/**
 * B 站内嵌播放器（FR5.1）：iframe player.bilibili.com 直载（对齐 Mac 端契约 C2
 * 参数集）；WebView 隔离实例——不上报任何状态回 App（只消费播放器本身）。
 * bvid 形态判定（BV + 10 位 [0-9A-Za-z]，对齐 BilibiliVideoLink 口径）：
 * av 形态/无号不内嵌，由外链按钮兜底。
 */
@SuppressLint("SetJavaScriptEnabled")
@Composable
fun BiliPlayer(bvid: String, modifier: Modifier = Modifier) {
    val playerUrl =
        "https://player.bilibili.com/player.html?bvid=$bvid&autoplay=0&danmaku=0&high_quality=1"
    AndroidView(
        modifier = modifier
            .fillMaxWidth()
            .aspectRatio(16f / 9f),
        factory = { context ->
            WebView(context).apply {
                settings.javaScriptEnabled = true
                settings.domStorageEnabled = true
                webViewClient = WebViewClient()
                webChromeClient = WebChromeClient()
                loadUrl(playerUrl)
            }
        },
        onRelease = { it.stopLoading(); it.destroy() },
    )
}

/**
 * 原文视图（FR6.1）：隔离 WebView 直接加载原 URL（对齐 Mac 端 OriginalPageView
 * 语义——不经只读面代理，Android 直访原站）。
 */
@SuppressLint("SetJavaScriptEnabled")
@Composable
fun OriginalWebView(url: String, modifier: Modifier = Modifier) {
    AndroidView(
        modifier = modifier.fillMaxWidth(),
        factory = { context ->
            WebView(context).apply {
                settings.javaScriptEnabled = true
                settings.domStorageEnabled = true
                webViewClient = WebViewClient()
                webChromeClient = WebChromeClient()
                loadUrl(url)
            }
        },
        onRelease = { it.stopLoading(); it.destroy() },
    )
}

/** bvid 提取：URL 含 BV 形态定长号才可内嵌（av 形态返 null 走外链兜底）。 */
fun bvidOf(url: String?): String? {
    if (url == null || !url.contains("bilibili.com")) return null
    val match = Regex("BV[0-9A-Za-z]{10}").find(url) ?: return null
    return match.value
}
