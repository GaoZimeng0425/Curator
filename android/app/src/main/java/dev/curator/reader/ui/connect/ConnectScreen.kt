package dev.curator.reader.ui.connect

import dev.curator.reader.ui.common.fadingEdges
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.journeyapps.barcodescanner.ScanContract
import com.journeyapps.barcodescanner.ScanOptions
import dev.curator.reader.ui.AppViewModel
import dev.curator.reader.ui.common.PrimaryButton
import dev.curator.reader.ui.common.GhostButton
import dev.curator.reader.ui.theme.LocalReaderColors

/**
 * 连接屏（FR7.1，Grok 风）：扫码主路（浅底黑字大按钮）+ 手动粘贴回退
 * （Surf2 底 24dp 圆角输入框）+ 试连校验（GET tree 通过才保存）。
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ConnectScreen(vm: AppViewModel) {
    var manualInput by remember { mutableStateOf("") }
    val colors = LocalReaderColors.current

    val scanner = rememberLauncherForActivityResult(ScanContract()) { result ->
        val contents = result.contents
        if (!contents.isNullOrEmpty()) {
            vm.saveFromPayload(contents)
        }
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .fadingEdges()
            .verticalScroll(rememberScrollState())
            .padding(horizontal = 24.dp, vertical = 48.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(16.dp, Alignment.CenterVertically),
    ) {
        Text(
            "Curator Reader",
            fontSize = 19.sp,
            lineHeight = 26.sp,
            color = colors.T1,
        )
        Text(
            "扫码连接 Mac 上的 Curator 资料库\n（Mac 端：设置 → 远程访问，开启后出示二维码）",
            fontSize = 13.sp,
            lineHeight = 19.sp,
            color = colors.T2,
            textAlign = TextAlign.Center,
        )

        PrimaryButton(
            text = if (vm.connecting) "连接中…" else "扫码配对",
            onClick = {
                vm.clearConnectError()
                scanner.launch(
                    ScanOptions()
                        .setDesiredBarcodeFormats(ScanOptions.QR_CODE)
                        .setPrompt("对准 Mac 设置页的配对二维码")
                        .setBeepEnabled(false)
                        .setOrientationLocked(true)
                )
            },
            modifier = Modifier.fillMaxWidth().height(52.dp),
            enabled = !vm.connecting,
        )

        Text("或手动粘贴配对内容", fontSize = 11.sp, color = colors.T3)
        OutlinedTextField(
            value = manualInput,
            onValueChange = { manualInput = it },
            modifier = Modifier.fillMaxWidth(),
            placeholder = {
                Text(
                    """{"v":1,"host":"<Mac 的地址>","port":43181,"token":"…"}""",
                    fontSize = 12.sp,
                    color = colors.T3,
                )
            },
            minLines = 2,
            enabled = !vm.connecting,
            shape = RoundedCornerShape(24.dp),
            colors = OutlinedTextFieldDefaults.colors(
                focusedContainerColor = colors.Surf2,
                unfocusedContainerColor = colors.Surf2,
                focusedBorderColor = androidx.compose.ui.graphics.Color.Transparent,
                unfocusedBorderColor = androidx.compose.ui.graphics.Color.Transparent,
                cursorColor = colors.Tint,
                focusedTextColor = colors.T1,
                unfocusedTextColor = colors.T1,
            ),
        )
        GhostButton(
            text = "连接",
            onClick = {
                vm.clearConnectError()
                vm.saveFromPayload(manualInput)
            },
            modifier = Modifier.fillMaxWidth(),
            enabled = !vm.connecting && manualInput.isNotBlank(),
        )

        if (vm.connecting) {
            CircularProgressIndicator(color = colors.Tint)
        }
        vm.connectError?.let { message ->
            Text(
                message,
                fontSize = 13.sp,
                color = colors.Err,
                textAlign = TextAlign.Center,
            )
        }
    }
}
