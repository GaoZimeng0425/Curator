package dev.curator.reader.ui.search

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.curator.reader.ui.AppViewModel
import dev.curator.reader.ui.common.EmptyState
import dev.curator.reader.ui.common.ErrorPane
import dev.curator.reader.ui.common.ItemRow
import dev.curator.reader.ui.common.ScreenHeader
import dev.curator.reader.ui.common.fadingEdges
import dev.curator.reader.ui.theme.LocalReaderColors

/**
 * 搜索屏（FR3.1，Grok 风）：Surf2 底 24dp 圆角输入框；多词加权搜索在 Mac 端执行
 * （语义与权重对齐 WikiQuery）；结果复用条目卡片，滚动到底加载下一页。
 */
@Composable
fun SearchScreen(
    vm: AppViewModel,
    onBack: () -> Unit,
    onOpenItem: (String) -> Unit,
    onChangeConnection: () -> Unit,
) {
    var input by androidx.compose.runtime.remember { androidx.compose.runtime.mutableStateOf(vm.searchState.submittedQuery ?: "") }
    val colors = LocalReaderColors.current

    Column(modifier = Modifier.fillMaxSize()) {
        ScreenHeader(
            title = "搜索",
            leading = {
                IconButton(onClick = onBack) {
                    Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "返回", tint = colors.T2)
                }
            },
        )
        OutlinedTextField(
            value = input,
            onValueChange = { input = it },
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 20.dp),
            placeholder = { Text("搜索标题/标签/描述/正文…", fontSize = 13.sp, color = colors.T3) },
            singleLine = true,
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
            keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
            keyboardActions = KeyboardActions(onSearch = { vm.submitSearch(input) }),
        )

        val state = vm.searchState
        Box(modifier = Modifier.weight(1f)) {
            when {
                state.loading -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    CircularProgressIndicator(color = colors.Tint)
                }
                state.error != null -> ErrorPane(
                    error = state.error,
                    onRetry = { state.submittedQuery?.let { vm.submitSearch(it) } },
                    onChangeConnection = onChangeConnection,
                )
                state.submittedQuery == null -> EmptyState("输入关键词搜索资料库\n（多词按 AND 匹配，标题权重最高）")
                else -> SearchResults(vm = vm, onOpenItem = onOpenItem)
            }
        }
    }
}

@Composable
private fun SearchResults(vm: AppViewModel, onOpenItem: (String) -> Unit) {
    val state = vm.searchState
    val colors = LocalReaderColors.current
    val listState = rememberLazyListState()
    val shouldLoadMore by remember {
        derivedStateOf {
            val last = listState.layoutInfo.visibleItemsInfo.lastOrNull()?.index ?: 0
            val total = listState.layoutInfo.totalItemsCount
            total > 0 && last >= total - 8
        }
    }
    LaunchedEffect(shouldLoadMore, state.page, state.totalPages) {
        if (shouldLoadMore) vm.loadNextSearchPage()
    }

    Column(modifier = Modifier.fillMaxSize()) {
        Text(
            "“${state.submittedQuery}” · ${state.results.size} 条",
            fontSize = 11.sp,
            color = colors.T3,
            modifier = Modifier.padding(horizontal = 20.dp, vertical = 8.dp),
        )
        LazyColumn(
            state = listState,
            modifier = Modifier.fillMaxSize().fadingEdges(),
            contentPadding = PaddingValues(bottom = 24.dp),
        ) {
            items(state.results, key = { it.id }) { item ->
                ItemRow(
                    item = item,
                    connection = vm.connection,
                    onClick = { onOpenItem(item.id) },
                )
            }
            if (state.loadingMore) {
                item {
                    Box(Modifier.fillMaxWidth().padding(12.dp), contentAlignment = Alignment.Center) {
                        CircularProgressIndicator(color = colors.Tint)
                    }
                }
            }
        }
    }
}
