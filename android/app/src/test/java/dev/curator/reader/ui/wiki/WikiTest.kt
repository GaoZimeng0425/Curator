package dev.curator.reader.ui.wiki

import dev.curator.reader.ui.pad.PadPane
import dev.curator.reader.ui.pad.PadState
import dev.curator.reader.ui.pad.showsSidebarPane
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Wiki 上手机与 Pad（2026-12-01：Mac 能看的手机也要能看） */
class WikiTest {
    @Test fun `条目链接认得出、别的链接不拦`() {
        assertEquals("a1b2c3d4", wikiItemIdOf("curator-item://a1b2c3d4"))
        assertNull(wikiItemIdOf("https://example.com"))
        assertNull(wikiItemIdOf("curator-item://not-an-id"))
    }

    @Test fun `Pad 横屏侧栏常驻、竖屏收起`() {
        assertTrue("Pad 横屏约 1360dp", showsSidebarPane(1363))
        assertFalse("Pad 竖屏约 900dp", showsSidebarPane(909))
    }

    @Test fun `Pad 的 Wiki 栏：从侧栏回去回到 Wiki，右栏不是库的选中项`() {
        val pad = PadState()
        pad.open("lib")
        pad.showWiki()
        pad.wikiSlug = "agent-记忆库"

        pad.openSidebar()
        pad.closeSidebar()

        assertEquals(PadPane.Wiki, pad.pane)
        assertEquals("agent-记忆库", pad.wikiSlug)
        assertEquals("库的选中项不动", "lib", pad.selectedId)
    }
}
