package dev.curator.reader.ui.share

import dev.curator.reader.ui.common.fadingEdges
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Folder
import androidx.compose.material.icons.outlined.Link
import androidx.compose.material.icons.outlined.Notes
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.curator.reader.data.ShareContentMapper
import dev.curator.reader.ui.common.DirectoryPickerList
import dev.curator.reader.ui.common.GhostButton
import dev.curator.reader.ui.common.LoadingImage
import dev.curator.reader.ui.common.PrimaryButton
import dev.curator.reader.ui.theme.LocalReaderColors
import kotlinx.coroutines.delay

/**
 * 分享收录面板（FR1.1/FR1.5/FR1.6 · 261122-android-share-capture）：
 * 预览 + 目录下拉（可空=落 _inbox）+ 提交 + ✓/错误就地反馈。
 * 三态：未连接引导（FR1.4）/ 检查中 / 就绪；成功 ✓ 后 1.2s 自动收（镜像扩展
 * 「✓ 自动关」）；失败给可操作文案与「打开 Curator Reader」出口，绝不自动重发。
 */
@Composable
fun ShareScreen(
    vm: ShareViewModel,
    extracted: ExtractedShare,
    onOpenReader: () -> Unit,
    onFinish: () -> Unit,
) {
    val colors = LocalReaderColors.current
    when (val state = vm.panelState) {
        SharePanelState.NeedsPairing -> PairingGuide(onOpenReader = onOpenReader)
        SharePanelState.Checking -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
            CircularProgressIndicator(color = colors.Tint)
        }
        is SharePanelState.Ready -> SharePanel(
            vm = vm,
            extracted = extracted,
            dirLoadFailed = state.dirLoadFailed,
            onOpenReader = onOpenReader,
            onFinish = onFinish,
        )
    }
}

// MARK: 引导态（FR1.4：未连接/旧配置——「在 Curator Reader（重新）扫码连接」）

@Composable
private fun PairingGuide(onOpenReader: () -> Unit) {
    val colors = LocalReaderColors.current
    Column(
        modifier = Modifier
            .fillMaxSize()
            .padding(24.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(14.dp, Alignment.CenterVertically),
    ) {
        Icon(Icons.Outlined.Folder, contentDescription = null, tint = colors.T3)
        Text("尚未连接 Curator", fontSize = 16.sp, fontWeight = FontWeight.SemiBold, color = colors.T1)
        Text(
            "在 Curator Reader（重新）扫码连接后，即可从分享菜单一键收录。",
            fontSize = 13.5.sp,
            color = colors.T2,
            textAlign = androidx.compose.ui.text.style.TextAlign.Center,
        )
        PrimaryButton(
            text = "打开 Curator Reader",
            onClick = onOpenReader,
            modifier = Modifier.testTag("share-open-reader-button"),
        )
    }
}

// MARK: 就绪面板

@Composable
private fun SharePanel(
    vm: ShareViewModel,
    extracted: ExtractedShare,
    dirLoadFailed: Boolean,
    onOpenReader: () -> Unit,
    onFinish: () -> Unit,
) {
    val colors = LocalReaderColors.current
    val result = vm.result
    var showDirSheet by remember { mutableStateOf(false) }

    // 成功 ✓ 即收：1.2s 后自动关（FR1.5 就地反馈 + 扩展同款收尾节奏）
    LaunchedEffect(result) {
        if (result is ShareSubmitResult.Success) {
            delay(1200)
            onFinish()
        }
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .fadingEdges()
            .verticalScroll(rememberScrollState())
            .padding(horizontal = 20.dp, vertical = 16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Text("收进 Curator", fontSize = 19.sp, fontWeight = FontWeight.SemiBold, color = colors.T1)

        SharePreview(extracted = extracted)

        // 目录选择（FR1.6）：可选、不强制；树拉取失败回退一键收（FR3.2/A4）
        if (dirLoadFailed) {
            Text(
                "目录拉取失败——将收进 _inbox（不阻断收录）",
                fontSize = 12.sp,
                color = colors.T2,
                modifier = Modifier.testTag("share-dir-fallback-note"),
            )
        } else {
            DirSelectorRow(
                selectedDir = vm.selectedDir,
                onClick = { showDirSheet = true },
            )
        }

        when (result) {
            is ShareSubmitResult.Success -> SuccessFeedback(result)
            is ShareSubmitResult.Failure -> FailureFeedback(result, onOpenReader)
            null -> Unit
        }

        if (result == null) {
            PrimaryButton(
                text = if (vm.submitting) "提交中…" else "收录",
                enabled = !vm.submitting,
                loading = vm.submitting,
                onClick = { vm.submit(extracted.content, extracted.imageOversize) },
                modifier = Modifier
                    .fillMaxWidth()
                    .testTag("share-submit-button"),
            )
        }
        Spacer(Modifier.height(12.dp))
    }

    if (showDirSheet) {
        DirSheet(
            vm = vm,
            onDismiss = { showDirSheet = false },
        )
    }
}

// MARK: 预览（FR1.2：仅展示——类型识别在 Mac 端，端侧不预判）

@Composable
private fun SharePreview(extracted: ExtractedShare) {
    val colors = LocalReaderColors.current
    val content = extracted.content
    // 预览与收录同一判定（2026-11-23 修订）：显示的就是将被收录的那条链接——
    // 旧预览另有「以 http 开头才算链接」的规则，「标题 + 链接」分享会显示成笔记。
    val link = content.url ?: content.text?.let(ShareContentMapper::webURLFromText)
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(14.dp))
            .background(colors.Surf)
            .padding(12.dp)
            .testTag("share-preview"),
    ) {
        if (extracted.imagePreviewUri != null && content.imageData != null) {
            LoadingImage(
                model = extracted.imagePreviewUri,
                contentDescription = "分享图片",
                modifier = Modifier
                    .size(64.dp)
                    .clip(RoundedCornerShape(10.dp)),
                contentScale = ContentScale.Fit,
                spinnerSize = 16.dp,
            )
            Spacer(Modifier.width(12.dp))
            Text(
                content.fallbackName ?: "分享图片",
                fontSize = 13.sp,
                color = colors.T2,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
            )
        } else if (link != null) {
            Icon(Icons.Outlined.Link, contentDescription = null, tint = colors.T3)
            Spacer(Modifier.width(8.dp))
            Text(
                link,
                fontSize = 13.sp,
                color = colors.T2,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
            )
        } else {
            Icon(Icons.Outlined.Notes, contentDescription = null, tint = colors.T3)
            Spacer(Modifier.width(8.dp))
            Text(
                content.text.orEmpty(),
                fontSize = 13.sp,
                color = colors.T2,
                maxLines = 4,
                overflow = TextOverflow.Ellipsis,
            )
        }
    }
}

// MARK: 目录选择行 + sheet（FR3.2 共用件）

@Composable
private fun DirSelectorRow(selectedDir: String?, onClick: () -> Unit) {
    val colors = LocalReaderColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(14.dp))
            .border(1.dp, colors.Border, RoundedCornerShape(14.dp))
            .clickable(onClick = onClick)
            .padding(horizontal = 14.dp, vertical = 13.dp)
            .testTag("share-dir-selector"),
    ) {
        Icon(Icons.Outlined.Folder, contentDescription = null, tint = colors.T3, modifier = Modifier.size(16.dp))
        Spacer(Modifier.width(8.dp))
        Text(
            if (selectedDir == null) "目录：不选（收进 _inbox）" else "目录：$selectedDir",
            fontSize = 13.sp,
            color = if (selectedDir == null) colors.T2 else colors.T1,
            modifier = Modifier.weight(1f),
        )
        Text("选择", fontSize = 12.sp, color = colors.T3)
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun DirSheet(vm: ShareViewModel, onDismiss: () -> Unit) {
    val colors = LocalReaderColors.current
    val ready = vm.panelState as? SharePanelState.Ready ?: return
    ModalBottomSheet(onDismissRequest = onDismiss) {
        Column(modifier = Modifier.padding(bottom = 24.dp)) {
            Text(
                "选择目录（可选）",
                fontSize = 16.sp,
                fontWeight = FontWeight.SemiBold,
                color = colors.T1,
                modifier = Modifier.padding(horizontal = 20.dp, vertical = 8.dp),
            )
            DirectoryPickerList(
                nodes = ready.dirNodes,
                selectedPath = vm.selectedDir,
                onSelect = { path ->
                    vm.selectDir(path)
                    onDismiss()
                },
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(max = 420.dp),
            )
        }
    }
}

// MARK: 结果反馈（FR1.5：就地、如实——existing 判重命中如实告知）

@Composable
private fun SuccessFeedback(result: ShareSubmitResult.Success) {
    val colors = LocalReaderColors.current
    val destination = result.destDir?.let { " → $it" } ?: " → _inbox"
    Text(
        if (result.existing) "✓ 已存在（判重命中，未重复收录）$destination" else "✓ 已收录$destination",
        fontSize = 14.sp,
        color = colors.T1,
        modifier = Modifier.testTag("share-result-text"),
    )
}

@Composable
private fun FailureFeedback(result: ShareSubmitResult.Failure, onOpenReader: () -> Unit) {
    val colors = LocalReaderColors.current
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Text(
            result.message,
            fontSize = 13.sp,
            color = colors.T2,
            modifier = Modifier.testTag("share-result-text"),
        )
        GhostButton(
            text = "打开 Curator Reader",
            onClick = onOpenReader,
            modifier = Modifier.testTag("share-open-reader-button"),
        )
    }
}
