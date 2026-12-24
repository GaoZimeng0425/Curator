package dev.curator.reader.ui.share

import android.app.Application
import android.content.Intent
import android.graphics.Color
import android.net.Uri
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.core.content.IntentCompat
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import androidx.lifecycle.viewmodel.compose.viewModel
import dev.curator.reader.MainActivity
import dev.curator.reader.ReaderApplication
import dev.curator.reader.data.ApiFactory
import dev.curator.reader.data.ConnectionPayload
import dev.curator.reader.data.LibraryRepository
import dev.curator.reader.data.ShareContentMapper
import dev.curator.reader.data.ThemeMode
import dev.curator.reader.data.TreeNode
import dev.curator.reader.ui.theme.ReaderTheme
import dev.curator.reader.ui.theme.isDarkTheme
import kotlinx.coroutines.launch
import java.io.ByteArrayOutputStream

/**
 * 系统分享入口（FR1.1 · 261122-android-share-capture）：ACTION_SEND 单条分享
 * （text/plain 与 image 两形态——manifest 只注册 SEND，多条分享在范围外）。
 * 面板语义（FR1.5/NFR3）：单次提交、零队列零缓存零重试、结果就地反馈；
 * 未连接（或配置不可用）→「在 Curator Reader（重新）扫码连接」引导态，不静默失败。
 */
class ShareActivity : ComponentActivity() {

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        val extracted = ShareContentExtractor.extract(intent, contentResolver)
        setContent {
            val vm: ShareViewModel = viewModel()
            // v1.2 修订 4/5：分享面板与主 App 共用同一份主题偏好；系统栏样式随主题
            ReaderTheme(theme = vm.themeMode) {
                val dark = isDarkTheme(vm.themeMode)
                DisposableEffect(dark) {
                    enableEdgeToEdge(
                        statusBarStyle = if (dark) {
                            SystemBarStyle.dark(Color.TRANSPARENT)
                        } else {
                            SystemBarStyle.light(Color.TRANSPARENT, Color.TRANSPARENT)
                        },
                        navigationBarStyle = if (dark) {
                            SystemBarStyle.dark(Color.TRANSPARENT)
                        } else {
                            SystemBarStyle.light(Color.TRANSPARENT, Color.TRANSPARENT)
                        },
                    )
                    onDispose { }
                }
                ShareScreen(
                    vm = vm,
                    extracted = extracted,
                    onOpenReader = {
                        startActivity(
                            Intent(this, MainActivity::class.java)
                                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        )
                        finish()
                    },
                    onFinish = { finish() },
                )
            }
        }
    }
}

/** 分享内容的提取产物：mapper 输入 + 图片超限标志（A2：超限如实报错、不压缩） */
data class ExtractedShare(
    val content: ShareContentMapper.SharedContent,
    val imagePreviewUri: Uri?,
    val imageOversize: Boolean,
)

/** ACTION_SEND extras 提取（IO 只在 Activity 线程做一次；镜像 ShareSubmission 的输入形态） */
object ShareContentExtractor {

    /** 图片字节上限沿用协议 10MB（A2：端侧不自动压缩，超限如实报错） */
    const val maxImageBytes = 10 * 1024 * 1024

    fun extract(intent: Intent, resolver: android.content.ContentResolver): ExtractedShare {
        val text = intent.getStringExtra(Intent.EXTRA_TEXT)?.takeIf { it.isNotBlank() }
        val subject = intent.getStringExtra(Intent.EXTRA_SUBJECT)?.takeIf { it.isNotBlank() }
        val hasImageType = intent.type?.startsWith("image/") == true

        var imageBytes: ByteArray? = null
        var oversize = false
        var previewUri: Uri? = null
        if (hasImageType) {
            val uri = IntentCompat.getParcelableExtra(intent, Intent.EXTRA_STREAM, Uri::class.java)
            if (uri != null) {
                previewUri = uri
                when (val read = readBounded(uri, resolver)) {
                    is ImageRead.Bytes -> imageBytes = read.bytes
                    ImageRead.Oversize -> oversize = true
                    ImageRead.Failed -> Unit
                }
            }
        }
        return ExtractedShare(
            content = ShareContentMapper.SharedContent(
                url = null,
                text = text,
                imageData = imageBytes,
                fallbackName = subject,
            ),
            imagePreviewUri = previewUri,
            imageOversize = oversize,
        )
    }

    private sealed interface ImageRead {
        data class Bytes(val bytes: ByteArray) : ImageRead
        data object Oversize : ImageRead
        data object Failed : ImageRead
    }

    /** 有界读取：超 10MB 立即停（不把超大图整个吃进内存），读失败按无图降级 */
    private fun readBounded(uri: Uri, resolver: android.content.ContentResolver): ImageRead {
        val stream = runCatching { resolver.openInputStream(uri) }.getOrNull() ?: return ImageRead.Failed
        stream.use { input ->
            val buffer = ByteArrayOutputStream()
            val chunk = ByteArray(64 * 1024)
            while (true) {
                val read = runCatching { input.read(chunk) }.getOrDefault(-1)
                if (read < 0) break
                if (buffer.size() + read > maxImageBytes) return ImageRead.Oversize
                buffer.write(chunk, 0, read)
            }
            return if (buffer.size() > 0) ImageRead.Bytes(buffer.toByteArray()) else ImageRead.Failed
        }
    }
}

/** 分享面板状态机（FR1.4/FR1.5）：连接引导 / 面板 / 提交结果三态 */
sealed interface SharePanelState {
    /** 连接配置缺失（未扫码或配置不完整）——引导重新扫码（FR1.4），不静默失败 */
    data object NeedsPairing : SharePanelState

    data object Checking : SharePanelState

    data class Ready(
        val dirNodes: List<TreeNode>,
        /** 目录树拉取失败：回退一键收落 _inbox，不阻断收录（FR3.2/A4） */
        val dirLoadFailed: Boolean,
    ) : SharePanelState
}

/** 提交结果（FR1.5：就地反馈，绝不自动重发） */
sealed interface ShareSubmitResult {
    /** ✓ 即收；existing = 判重命中，如实告知「已存在」 */
    data class Success(val existing: Boolean, val destDir: String?) : ShareSubmitResult

    data class Failure(val message: String) : ShareSubmitResult
}

class ShareViewModel(app: Application) : AndroidViewModel(app) {
    private val store = (app as ReaderApplication).connectionStore
    private val themeStore = (app as ReaderApplication).themeStore
    private var connection: ConnectionPayload? = null

    var panelState by mutableStateOf<SharePanelState>(SharePanelState.Checking)
        private set
    var selectedDir by mutableStateOf<String?>(null)
        private set
    var submitting by mutableStateOf(false)
        private set
    var result by mutableStateOf<ShareSubmitResult?>(null)
        private set

    /** 主题模式（v1.2 修订 4）：与主 App 共用 ThemeStore，面板随全局主题 */
    var themeMode by mutableStateOf(ThemeMode.System)
        private set

    init {
        viewModelScope.launch {
            themeMode = themeStore.current()
        }
        viewModelScope.launch {
            val saved = store.current()
            if (saved == null) {
                // FR1.4：未扫码/旧配置不完整——引导态而非报错堆栈（NFR5）
                panelState = SharePanelState.NeedsPairing
                return@launch
            }
            connection = saved
            // 目录树现读（A4：不缓存）；失败回退一键收——不选目录落 _inbox（FR3.2）
            LibraryRepository(ApiFactory.create(saved)).tree().fold(
                onSuccess = { panelState = SharePanelState.Ready(it.nodes, dirLoadFailed = false) },
                onFailure = { panelState = SharePanelState.Ready(emptyList(), dirLoadFailed = true) },
            )
        }
    }

    fun selectDir(path: String?) {
        selectedDir = path
    }

    /** 单次提交（零队列零缓存零重试，FR1.5/NFR3）；结果就地反馈 */
    fun submit(content: ShareContentMapper.SharedContent, imageOversize: Boolean) {
        if (submitting) return
        val saved = connection ?: run {
            panelState = SharePanelState.NeedsPairing
            return
        }
        val mapped = ShareContentMapper.map(content, selectedDir)
        if (mapped == null) {
            result = ShareSubmitResult.Failure(
                if (imageOversize) {
                    "图片超过 10MB 上限——不支持自动压缩，请裁剪后重试"
                } else {
                    "无法识别的分享内容"
                },
            )
            return
        }
        submitting = true
        viewModelScope.launch {
            LibraryRepository(ApiFactory.create(saved), saved.unreachableMessage).submitCapture(mapped).fold(
                onSuccess = { outcome ->
                    submitting = false
                    result = ShareSubmitResult.Success(existing = outcome.isExisting, destDir = selectedDir)
                },
                onFailure = { error ->
                    submitting = false
                    result = ShareSubmitResult.Failure(
                        error.message ?: "提交失败——请确认 Mac 在线，且手机能连到它",
                    )
                },
            )
        }
    }
}
