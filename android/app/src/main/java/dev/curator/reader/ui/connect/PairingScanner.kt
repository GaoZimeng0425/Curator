package dev.curator.reader.ui.connect

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.compose.runtime.Composable
import com.journeyapps.barcodescanner.ScanContract
import com.journeyapps.barcodescanner.ScanOptions
import dev.curator.reader.ui.AppViewModel

/**
 * 扫配对码：连接屏的「扫码配对」和设置里的「重新扫码」共用。调用返回的函数就打开相机，
 * 扫到了去试连；用户取消就什么都不做。
 */
@Composable
fun rememberPairingScanner(vm: AppViewModel): () -> Unit {
    val camera = rememberLauncherForActivityResult(ScanContract()) { result ->
        val contents = result.contents
        if (!contents.isNullOrEmpty()) {
            vm.saveFromPayload(contents)
        }
    }
    return {
        vm.clearConnectError()
        camera.launch(
            ScanOptions()
                .setDesiredBarcodeFormats(ScanOptions.QR_CODE)
                .setPrompt("对准 Mac 设置页的配对二维码")
                .setBeepEnabled(false)
                .setOrientationLocked(true)
        )
    }
}
