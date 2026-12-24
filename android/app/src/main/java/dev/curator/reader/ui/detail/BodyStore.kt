package dev.curator.reader.ui.detail

import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async

/** 旋转屏幕、来回点几条时够用 */
private const val KEPT_BODIES = 4

/**
 * 正文在后台线程解析；同一条正文只解析一次，最近几条留着——旋转屏幕、退出再进来直接用。
 * [scope] 要活得比界面长，解析到一半旋转屏幕也不重来。只在主线程上调。
 */
class BodyStore(
    private val scope: CoroutineScope,
    private val dispatcher: CoroutineDispatcher = Dispatchers.IO,
    private val parse: (markdown: String, itemUrl: String?) -> BodyContent = ::parseBody,
) {
    private val recent = LinkedHashMap<Pair<String, String?>, Deferred<BodyContent>>(KEPT_BODIES, 0.75f, true)

    fun load(markdown: String, itemUrl: String?): Deferred<BodyContent> {
        val body = recent.getOrPut(markdown to itemUrl) { scope.async(dispatcher) { parse(markdown, itemUrl) } }
        if (recent.size > KEPT_BODIES) recent.remove(recent.keys.first())
        return body
    }
}
