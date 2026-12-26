package dev.curator.reader.ui.detail

import android.annotation.SuppressLint
import android.os.Build
import android.webkit.WebChromeClient
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.runtime.Composable
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.viewinterop.AndroidView
import androidx.webkit.WebSettingsCompat
import dev.curator.reader.ui.common.LoadingSpinner
import dev.curator.reader.ui.theme.LocalReaderColors
import java.net.URI

/**
 * WebView 内容随主题暗色化（2026-11-23）：底色只管「皮」，页面内容由站点渲染——
 * 浅色站在深色主题下就是白块；算法暗化让 Chromium 自动反色暗化内容。
 * API 33+ setAlgorithmicDarkeningAllowed（跟随系统深色模式——应用内覆盖主题时以系统为准，
 * androidx 限制如实记录）；API 29-32 setForceDark（跟随应用内主题开关）；<29 不暗化。
 */
fun applyContentDarkening(settings: WebSettings, dark: Boolean) {
    try {
        if (Build.VERSION.SDK_INT >= 33) {
            WebSettingsCompat.setAlgorithmicDarkeningAllowed(settings, dark)
        } else {
            @Suppress("DEPRECATION")
            WebSettingsCompat.setForceDark(
                settings,
                if (dark) WebSettingsCompat.FORCE_DARK_ON else WebSettingsCompat.FORCE_DARK_OFF,
            )
        }
    } catch (_: Exception) {
        // 设备 WebView 不支持暗化特性（NoSuchMethod/FeatureNotSupported 等）：内容保持站点原样（降级不阻断）
    }
}

/**
 * B 站内嵌播放器（FR5.1）：iframe player.bilibili.com 直载（对齐 Mac 端契约 C2
 * 参数集）；WebView 隔离实例——不上报任何状态回 App（只消费播放器本身）。
 * bvid 形态判定（BV + 10 位 [0-9A-Za-z]，对齐 BilibiliVideoLink 口径）：
 * av 形态/无号不内嵌，由外链按钮兜底。
 * v1.2 修订 5：构造即预设主题底色（深=黑/浅=白），消除加载期白闪。
 */
@SuppressLint("SetJavaScriptEnabled")
@Composable
fun BiliPlayer(
    bvid: String,
    modifier: Modifier = Modifier,
    backgroundColor: Int = android.graphics.Color.TRANSPARENT,
    darkContent: Boolean = false,
) {
    val playerUrl =
        "https://player.bilibili.com/player.html?bvid=$bvid&autoplay=0&danmaku=0&high_quality=1"
    // clipToBounds（v1.2 修订 7）：Compose 的 AndroidView 绘制不带裁剪，WebView 会把底色
    // 清到整个裁剪区——不裁则盖住滚动容器里先于播放器绘制的内容（标题/图条）。真机实锤同原文态。
    var arrived by remember(bvid) { mutableStateOf(false) }
    Box(
        modifier = modifier
            .fillMaxWidth()
            .aspectRatio(16f / 9f)
            .clipToBounds(),
        contentAlignment = Alignment.Center,
    ) {
        AndroidView(
            modifier = Modifier.matchParentSize(),
            factory = { context ->
                WebView(context).apply {
                    setBackgroundColor(backgroundColor)
                    settings.javaScriptEnabled = true
                    settings.domStorageEnabled = true
                    applyContentDarkening(settings, darkContent)
                    webViewClient = object : WebViewClient() {
                        override fun onPageFinished(view: WebView?, url: String?) {
                            arrived = true
                        }
                    }
                    webChromeClient = WebChromeClient()
                    loadUrl(playerUrl)
                }
            },
            update = { applyContentDarkening(it.settings, darkContent) },
            onRelease = { it.stopLoading(); it.destroy() },
        )
        if (!arrived) {
            Box(
                Modifier.matchParentSize().background(LocalReaderColors.current.Surf),
                contentAlignment = Alignment.Center,
            ) { LoadingSpinner() }
        }
    }
}

/**
 * 原文视图（FR6.1）：隔离 WebView 直接加载原 URL（对齐 Mac 端 OriginalPageView
 * 语义——不经只读面代理，Android 直访原站）。
 * **保活版（2026-11-23 组件切换改造）**：WebView 实例由 [rememberOriginalWebView]
 * 在 DetailScreen 常驻层持有——正文/原文互斥切换只换可见层，切回原文**不重载**
 * （滚动/页面状态保留）。此处只做轻壳挂载；主题底色经 update 每组合刷新（切主题即时生效）。
 */
@SuppressLint("SetJavaScriptEnabled")
@Composable
fun OriginalWebView(
    webView: WebView,
    modifier: Modifier = Modifier,
    backgroundColor: Int = android.graphics.Color.TRANSPARENT,
    darkContent: Boolean = false,
) {
    // 变更守卫（v1.2 修订 6）：setBackgroundColor/暗化同值重设也会触发 WebView 基底
    // 一次多余重绘（toggle 链路上剩余的一帧重绘来源）——只在值变化时落。
    val applied = remember { mutableStateOf<Pair<Int, Boolean>?>(null) }
    AndroidView(
        modifier = modifier,
        factory = { webView },
        update = {
            val key = backgroundColor to darkContent
            if (applied.value != key) {
                it.setBackgroundColor(backgroundColor)
                applyContentDarkening(it.settings, darkContent)
                applied.value = key
            }
        },
    )
}

/**
 * 常驻持有原文 WebView（DetailScreen 层调用，位于正文/原文 if 之外——
 * 离开组合的唯一时机是换条目（url key 变化）或退出详情屏，两者都应销毁重建）。
 * 创建即 loadUrl（首次进入原文态前预载，秒切）；进度与「页面已经画出来」回传经共享 MutableState
 * （回调持有 state 对象本身，避免捕获过期 lambda）；站内链接 WebView 内跳转。
 * 创建期即预设主题底色 + 内容暗化（v1.2 修订 6：首帧即主题色，绝无白帧）；
 * 主题运行时切换经 OriginalWebView 的 update 变更守卫落（remember 只 key url）。
 * DisposableEffect 负责旧实例/离开时 destroy。
 */
@SuppressLint("SetJavaScriptEnabled")
@Composable
fun rememberOriginalWebView(
    url: String,
    progress: MutableState<Int>,
    arrived: MutableState<Boolean>,
    backgroundColorArgb: Int,
    darkContent: Boolean,
): WebView {
    val context = androidx.compose.ui.platform.LocalContext.current
    val webView = remember(url) {
        WebView(context).apply {
            setBackgroundColor(backgroundColorArgb)
            settings.javaScriptEnabled = true
            settings.domStorageEnabled = true
            applyContentDarkening(settings, darkContent)
            webViewClient = object : WebViewClient() {
                override fun onPageCommitVisible(view: WebView?, url: String?) {
                    arrived.value = true
                }

                // 没打开时 WebView 自己有错误页，这里也收起骨架让它露出来
                override fun onPageFinished(view: WebView?, url: String?) {
                    arrived.value = true
                    progress.value = 100
                }
            }
            webChromeClient = object : WebChromeClient() {
                override fun onProgressChanged(view: WebView?, newProgress: Int) {
                    progress.value = newProgress
                }
            }
            loadUrl(url)
        }
    }
    androidx.compose.runtime.DisposableEffect(webView) {
        onDispose {
            webView.stopLoading()
            webView.destroy()
        }
    }
    return webView
}

/**
 * B 站链接判定（对齐 Mac 端 VideoPlaybackArea 播放支持三态）：`bilibili.com` 主站（含子域）
 * 或 `b23.tv` 短链。2026-11-23 修订：旧判定 `contains("bilibili.com")` 漏掉 b23.tv——
 * 短链条目在播放器位既无内嵌也无「在 B 站打开」；按 host 判定后与 Mac 端一致退化外链。
 */
fun isBilibiliLink(url: String?): Boolean {
    if (url == null) return false
    val host = runCatching { URI(url).host?.lowercase() }.getOrNull() ?: return false
    return host == "b23.tv" || host == "bilibili.com" || host.endsWith(".bilibili.com")
}

/** bvid 提取：B 站链接含 BV 形态定长号才可内嵌（av/b23 形态返 null 走外链兜底）。 */
fun bvidOf(url: String?): String? {
    if (url == null || !isBilibiliLink(url)) return null
    val match = Regex("BV[0-9A-Za-z]{10}").find(url) ?: return null
    return match.value
}

/**
 * 来源行文案（2026-11-24 用户裁决「打开原链接放标题下方一行来源」）：链接的站点域名（小写）；
 * 解析不出 host 返回 null，由调用方回退文案。
 */
fun sourceHost(url: String?): String? {
    if (url == null) return null
    return runCatching { URI(url).host?.lowercase() }.getOrNull()?.takeIf { it.isNotBlank() }
}

/**
 * 「打开原链接」的外跳地址：B 站 BV 视频走 App 深链 `bilibili://video/<bvid>`（本机 B 站 App
 * 接得住，`pm resolve-activity` 实测），其余原样。深链无接收方时由调用方退回原地址。
 */
fun externalOpenUri(url: String): String {
    val bvid = bvidOf(url)
    return if (bvid != null) "bilibili://video/$bvid" else url
}
