package dev.curator.reader.ui.detail

import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Test

/** 正文在后台解析，同一条不重复解析 */
@OptIn(ExperimentalCoroutinesApi::class)
class BodyStoreTest {
    private val parsed = mutableListOf<String>()

    /** 假的解析：图的地址就是正文，看得出拿到的是哪一条 */
    private fun TestScope.store() = BodyStore(this, StandardTestDispatcher(testScheduler)) { markdown, _ ->
        parsed += markdown
        BodyContent(emptyList(), listOf(BodyImage(markdown)))
    }

    @Test
    fun `要的时候不等解析，解析完拿到结果`() = runTest {
        val body = store().load("甲", null)
        assertFalse("还没解析就先返回，标题和 meta 不用等", body.isCompleted)
        assertEquals("甲", body.await().images.single().url)
    }

    @Test
    fun `同一条正文只解析一次，解析途中再要也一样`() = runTest {
        val store = store()
        store.load("甲", null)
        store.load("甲", null)
        advanceUntilIdle()
        assertEquals("甲", store.load("甲", null).await().images.single().url)
        assertEquals(listOf("甲"), parsed)
    }

    @Test
    fun `条目链接不同要分开解析：相对地址补出来不一样`() = runTest {
        val store = store()
        store.load("甲", "https://example.com/1").await()
        store.load("甲", "https://example.com/2").await()
        assertEquals(listOf("甲", "甲"), parsed)
    }

    @Test
    fun `只留最近几条，刚看过的留着`() = runTest {
        val store = store()
        listOf("1", "2", "3", "4").forEach { store.load(it, null).await() }
        store.load("1", null).await()
        store.load("5", null).await()
        parsed.clear()

        store.load("1", null).await()
        assertEquals("1 刚看过，还在", emptyList<String>(), parsed)
        store.load("2", null).await()
        assertEquals("2 最久没看，让出去了", listOf("2"), parsed)
    }
}
