package dev.curator.reader.ui.common

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Test

/** 画 SVG 时数图层、看时限：不管文件怎么写，只看 AndroidSVG 真的动了几下画布 */
class DrawingWatchTest {
    /** 只记 saveCount 的假画布。真的 Canvas 从 1 开始，每次 save、saveLayer 加一，restore 减一 */
    private class FakeCanvas(private val watch: DrawingWatch) {
        private var saves = 1

        fun saved(inside: () -> Unit) {
            watch.step(saves++)
            inside()
            watch.step(saves--)
        }

        fun layer(inside: () -> Unit = {}) {
            watch.openLayer(saves++)
            inside()
            watch.step(saves--)
        }

        fun nested(times: Int, inside: () -> Unit = {}): Unit =
            if (times == 0) inside() else saved { layer { nested(times - 1, inside) } }
    }

    private fun layersIn(draw: FakeCanvas.() -> Unit): Int = DrawingWatch { false }.also { FakeCanvas(it).draw() }.mostLayers

    // MARK: 数图层

    @Test
    fun `一层套一层的才一起占内存，关了的不再算`() {
        assertEquals(0, layersIn { saved {} })
        assertEquals(40, layersIn { nested(40) })
        assertEquals("并排的不同时开着", 3, layersIn { repeat(500) { nested(3) } })
        assertEquals("蒙版：自己一张，画完再叠一张，里面两张先后开关", 3, layersIn { layer { layer { repeat(2) { layer() } } } })
        assertEquals(6, layersIn { nested(4); nested(3) { layer { nested(2) } } })
    }

    @Test
    fun `层数越多画得越小，太多就不画`() {
        assertEquals("平常的几层不缩", 4096, maxEdgeFor(100.0, 100.0, 3))
        assertEquals("画布加 15 层图层，一共还是 256MB", 2048, maxEdgeFor(100.0, 100.0, 15))
        assertEquals(1024, maxEdgeFor(100.0, 100.0, 63))
        assertNull(maxEdgeFor(100.0, 100.0, 64))
        assertEquals("又扁又长的画布小，多几层也不用缩", 4096, maxEdgeFor(400.0, 100.0, 15))
        assertEquals(4096, maxEdgeFor(100.0, 400.0, 15))
    }

    // MARK: 停下来

    @Test
    fun `到时限就停；绕回自己、没有底的也停`() {
        var steps = 0
        assertThrows(NotPictureException::class.java) {
            FakeCanvas(DrawingWatch { ++steps > 1000 }).run { while (true) saved {} }
        }
        assertEquals("到点后一步都不多走", 1001, steps)

        val endless = FakeCanvas(DrawingWatch { false })
        fun again(): Unit = endless.saved(::again)
        assertThrows(NotPictureException::class.java) { again() }
    }

    @Test
    fun `不要这张图了就停`() {
        Thread.currentThread().interrupt()
        assertThrows(InterruptedException::class.java) { FakeCanvas(DrawingWatch { false }).saved {} }
        assertFalse("中断标记已经用掉", Thread.interrupted())
    }
}
