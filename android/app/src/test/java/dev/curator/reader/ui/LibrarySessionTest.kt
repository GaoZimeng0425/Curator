package dev.curator.reader.ui

import androidx.lifecycle.ViewModelProvider
import androidx.lifecycle.viewmodel.initializer
import androidx.lifecycle.viewmodel.viewModelFactory
import dev.curator.reader.data.ApiFactory
import dev.curator.reader.data.ConnectionPayload
import dev.curator.reader.data.LibraryRepository
import dev.curator.reader.data.ReadApi
import dev.curator.reader.data.TreeNode
import dev.curator.reader.data.TreeResponse
import dev.curator.reader.data.WikiPagesResponse
import dev.curator.reader.ui.gallery.GalleryViewModel
import dev.curator.reader.ui.wiki.WikiListState
import dev.curator.reader.ui.wiki.WikiViewModel
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Test

/** 换一台 Mac：换之前发出、换之后才回来的请求，不能写进新的资料库 */
@OptIn(ExperimentalCoroutinesApi::class)
class LibrarySessionTest {
    /** 由测试决定什么时候回的 Mac；没用到的接口照真的走 */
    private class SlowMac(
        private val real: ReadApi = ApiFactory.create(ConnectionPayload(v = 1, host = "127.0.0.1", port = 1, token = "t")),
    ) : ReadApi by real {
        val tree = CompletableDeferred<TreeResponse>()
        val wiki = CompletableDeferred<WikiPagesResponse>()

        override suspend fun tree() = tree.await()
        override suspend fun wikiPages() = wiki.await()
    }

    private val main = StandardTestDispatcher()

    @Before fun setUp() = Dispatchers.setMain(main)

    @After fun tearDown() = Dispatchers.resetMain()

    private fun treeOf(name: String) = TreeResponse(listOf(TreeNode(name = name, path = name, count = 1, children = emptyList())))

    @Test fun `换连接之后，旧 Mac 才回来的内容不会盖掉新的`() = runTest(main) {
        val shown = mutableListOf<String>()
        val oldMac = SlowMac()
        val newMac = SlowMac()
        val old = openTree(oldMac, shown)
        runCurrent()

        old.close()
        val new = openTree(newMac, shown)
        runCurrent()
        newMac.tree.complete(treeOf("新"))
        runCurrent()
        oldMac.tree.complete(treeOf("旧"))
        runCurrent()

        assertEquals(listOf("新"), shown)
        new.close()
    }

    @Test fun `刚好在换的那一刻回来、还没轮到写的，也不写`() = runTest(main) {
        val shown = mutableListOf<String>()
        val oldMac = SlowMac()
        val newMac = SlowMac()
        val old = openTree(oldMac, shown)
        val new = openTree(newMac, shown)
        runCurrent()

        oldMac.tree.complete(treeOf("旧"))
        newMac.tree.complete(treeOf("新"))
        old.close()
        runCurrent()

        assertEquals(listOf("新"), shown)
        new.close()
    }

    @Test fun `挂在上面的页面一起清掉：没回来的请求作废，失败重取也注销`() = runTest(main) {
        val mac = SlowMac()
        val session = LibrarySession("a", this)
        val registered = mutableSetOf("wiki")
        val factory = viewModelFactory {
            initializer { WikiViewModel(LibraryRepository(mac)).also { it.detach = { registered -= "wiki" } } }
        }
        val wiki = ViewModelProvider.create(session, factory)[WikiViewModel::class]
        runCurrent()

        session.close()
        mac.wiki.complete(WikiPagesResponse(emptyList()))
        runCurrent()

        assertEquals(WikiListState.Loading, wiki.listState)
        assertEquals(emptySet<String>(), registered)
    }

    @Test fun `看图的状态连着时一直是同一份，换了就是新的`() {
        val session = LibrarySession("a", TestScope(main))
        val gallery = ViewModelProvider.create(session)[GalleryViewModel::class]
        gallery.ledger.retry("http://mac/cover")
        assertEquals(1, ViewModelProvider.create(session)[GalleryViewModel::class].ledger.attempt("http://mac/cover"))

        session.close()

        assertEquals(0, ViewModelProvider.create(session)[GalleryViewModel::class].ledger.attempt("http://mac/cover"))
    }

    /** 开始一段连接，取一次目录树，回来的目录名记进 [shown] */
    private fun TestScope.openTree(mac: ReadApi, shown: MutableList<String>): LibrarySession {
        val session = LibrarySession("s", this)
        val repository = LibraryRepository(mac)
        session.launch {
            repository.tree().onSuccess { tree -> shown += tree.nodes.map { it.name } }
        }
        return session
    }
}
