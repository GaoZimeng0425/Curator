package dev.curator.reader.ui.pad

import org.junit.Assert.assertEquals
import org.junit.Test

/** Pad 双栏换范围后选中项的判定（口径同 Mac 端 D2：在就不动、不在选第一条、空则清空；没选中时不替用户选）。 */
class PadSelectionTest {

    @Test fun `选中项还在新列表里就不动`() {
        assertEquals(SelectionReconcile.Keep, reconcileSelection("b", listOf("a", "b", "c")))
        // 换了位置也在
        assertEquals(SelectionReconcile.Keep, reconcileSelection("c", listOf("c", "a")))
    }

    @Test fun `选中项不在新列表就选第一条`() {
        assertEquals(SelectionReconcile.Pick("x"), reconcileSelection("b", listOf("x", "y")))
        assertEquals(SelectionReconcile.Pick("only"), reconcileSelection("b", listOf("only")))
    }

    @Test fun `新范围为空就清空选中`() {
        assertEquals(SelectionReconcile.Clear, reconcileSelection("b", emptyList()))
    }

    @Test fun `没选中时不替用户选第一条`() {
        // 启动、以及在空态下换范围：右栏保持空态
        assertEquals(SelectionReconcile.Keep, reconcileSelection(null, listOf("x", "y")))
        assertEquals(SelectionReconcile.Clear, reconcileSelection(null, emptyList()))
    }
}
