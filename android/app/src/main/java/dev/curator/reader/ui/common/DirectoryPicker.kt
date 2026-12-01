package dev.curator.reader.ui.common

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Folder
import androidx.compose.material.icons.outlined.KeyboardArrowDown
import androidx.compose.material.icons.outlined.KeyboardArrowRight
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.curator.reader.data.TreeNode
import dev.curator.reader.ui.theme.LocalReaderColors

/**
 * 共用目录选择器（FR3.2 · 261122-android-share-capture）：分享面板与详情页同一套。
 * 纯 UI 组件——目录树由调用方提供（分享面板现读 GET tree、失败回退一键收 `_inbox`
 * 不阻断收录；详情页用 AppViewModel.treeState 经既有状态流）。层级展开选择，
 * path 取 TreeNode.path（相对资料库根，服务端 WikiSlug 安全化产物，端侧不再校验）。
 * 首行恒为「收进 _inbox（不选目录）」= onSelect(null)。
 */
@Composable
fun DirectoryPickerList(
    nodes: List<TreeNode>,
    selectedPath: String?,
    onSelect: (String?) -> Unit,
    modifier: Modifier = Modifier,
) {
    var expanded by remember { mutableStateOf(setOf<String>()) }
    val rows = remember(nodes, expanded) { flattenRows(nodes, expanded) }

    LazyColumn(modifier = modifier.fadingEdges().testTag("directory-picker")) {
        item {
            PickerRow(
                label = "收进 _inbox（不选目录）",
                count = null,
                depth = 0,
                selected = selectedPath == null,
                chevron = null,
                onClick = { onSelect(null) },
                tag = "directory-picker-inbox",
            )
        }
        items(rows, key = { it.node.path }) { row ->
            val node = row.node
            PickerRow(
                label = node.name,
                count = node.count,
                depth = row.depth + 1,
                selected = selectedPath == node.path,
                chevron = if (node.children.isEmpty()) null else node.path in expanded,
                onClick = {
                    onSelect(node.path)
                    if (node.children.isNotEmpty()) {
                        expanded = expanded + node.path
                    }
                },
                onChevron = {
                    expanded = if (node.path in expanded) expanded - node.path else expanded + node.path
                },
                tag = "directory-picker-row-${node.path}",
            )
        }
    }
}

/** 展开态的可见行（depth 相对顶层目录；children 仅在父目录展开时进入） */
private data class PickerRow(val node: TreeNode, val depth: Int)

private fun flattenRows(nodes: List<TreeNode>, expanded: Set<String>): List<PickerRow> {
    val result = mutableListOf<PickerRow>()
    fun walk(list: List<TreeNode>, depth: Int) {
        for (node in list) {
            result.add(PickerRow(node, depth))
            if (node.path in expanded) walk(node.children, depth + 1)
        }
    }
    walk(nodes, 0)
    return result
}

@Composable
private fun PickerRow(
    label: String,
    count: Int?,
    depth: Int,
    selected: Boolean,
    chevron: Boolean?,
    onClick: () -> Unit,
    tag: String,
    onChevron: (() -> Unit)? = null,
) {
    val colors = LocalReaderColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .testTag(tag)
            .clip(RoundedCornerShape(12.dp))
            .background(if (selected) colors.Surf2 else androidx.compose.ui.graphics.Color.Transparent)
            .clickable(onClick = onClick)
            .padding(horizontal = 16.dp + 18.dp * depth, vertical = 11.dp),
    ) {
        Icon(
            Icons.Outlined.Folder,
            contentDescription = null,
            tint = if (selected) colors.Tint else colors.T3,
            modifier = Modifier.size(17.dp),
        )
        Spacer(Modifier.width(8.dp))
        Text(
            label,
            fontSize = 14.sp,
            fontWeight = if (selected) FontWeight.Medium else FontWeight.Normal,
            color = if (selected) colors.T1 else colors.T2,
            modifier = Modifier.weight(1f),
        )
        if (count != null) {
            Text("$count", fontSize = 11.sp, color = colors.T3)
            Spacer(Modifier.width(8.dp))
        }
        if (chevron != null) {
            val arrow = if (chevron) Icons.Outlined.KeyboardArrowDown else Icons.Outlined.KeyboardArrowRight
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier
                    .clip(RoundedCornerShape(8.dp))
                    .clickable(enabled = onChevron != null) { onChevron?.invoke() }
                    .padding(4.dp),
            ) {
                Icon(arrow, contentDescription = if (chevron) "收起" else "展开", tint = colors.T3, modifier = Modifier.size(18.dp))
            }
        }
    }
}
