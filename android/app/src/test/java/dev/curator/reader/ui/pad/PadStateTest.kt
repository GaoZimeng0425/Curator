package dev.curator.reader.ui.pad

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * 右栏看的始终是最后点开的那一条（2026-12-01）：此前来源态下在手机形态又点开别的条目，
 * 拉宽后左栏记着 A、右栏画的却是 B；缩窄时右栏开着的「已在库」那条也不会在手机上打开。
 */
class PadStateTest {
    @Test fun `库列表态：打开与清空都落在库的选中项上`() {
        val pad = PadState()
        pad.open("a")
        assertEquals("a", pad.selectedId)
        assertEquals("a", pad.openedLibraryId)

        pad.clearSelection()
        assertNull(pad.openedLibraryId)
    }

    @Test fun `来源态：手机上点开的那条成为右栏的那条，库的选中项不动`() {
        val pad = PadState()
        pad.open("lib")
        pad.showSource("bilibili")
        pad.sourceLibraryId = "a"

        pad.open("b")

        assertEquals("右栏是最后点开的 b，不是之前的 a", "b", pad.openedLibraryId)
        assertEquals("回到库列表时，库的选中项还是原来那条", "lib", pad.selectedId)
        assertNull(pad.sourcePreviewId)
    }

    @Test fun `来源态：离开详情收掉来源那边的内容`() {
        val pad = PadState()
        pad.showSource("dia")
        pad.open("a")
        pad.sourcePreviewId = "p"

        pad.clearSelection()

        assertNull(pad.openedLibraryId)
        assertNull(pad.sourcePreviewId)
    }

    @Test fun `回到库列表：右栏回到库的选中项`() {
        val pad = PadState()
        pad.open("lib")
        pad.showSource("bilibili")
        pad.open("a")

        pad.showLibrary()

        assertEquals("lib", pad.openedLibraryId)
    }
}
