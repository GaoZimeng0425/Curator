package dev.curator.reader.ui.gallery

import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** 大图页的几何：放在哪、放多大、拖到哪为止 */
class ViewerGeometryTest {
    private val window = Size(1000f, 2000f)

    /** 让开上下控件之后的一块，正中是 (500, 950) */
    private val area = Rect(0f, 200f, 1000f, 1700f)

    /** 横图：1 倍时 1000 × 500 */
    private val wide = Stage(window, area, ratio = 2f)

    /** 竖图：1 倍时 750 × 1500 */
    private val tall = Stage(window, area, ratio = 0.5f)

    private fun assertAt(x: Float, y: Float, placement: Placement) {
        assertEquals("x", x, placement.center.x, 0.01f)
        assertEquals("y", y, placement.center.y, 0.01f)
    }

    // MARK: 没放大时

    @Test
    fun `没放大时刚好放得下，停在正中`() {
        assertEquals(Size(1000f, 500f), wide.fitted)
        assertEquals(Size(750f, 1500f), tall.fitted)
        assertAt(500f, 950f, wide.rest)
    }

    @Test
    fun `窗口矮到放不下就用整个窗口`() {
        assertEquals(Rect(0f, 100f, 1000f, 1700f), stageArea(window, top = 100f, bottom = 300f, minHeight = 500f))
        assertEquals(Rect(0f, 0f, 2000f, 800f), stageArea(Size(2000f, 800f), top = 100f, bottom = 300f, minHeight = 500f))
    }

    // MARK: 双击

    @Test
    fun `双击放大到铺满窗口，再双击复原`() {
        val filled = wide.toggled(wide.rest, Offset(500f, 950f))
        assertEquals("500 高的图要 4 倍才铺满 2000", 4f, filled.scale, 0.001f)
        assertAt(500f, 1000f, filled)
        assertEquals(wide.rest, wide.toggled(filled, Offset(100f, 100f)))
    }

    @Test
    fun `差一点就铺满的图也至少放大到 2 倍`() {
        assertEquals(2f, tall.toggled(tall.rest, Offset(500f, 950f)).scale, 0.001f)
    }

    @Test
    fun `双击边上：放大后图的边贴着窗口的边，不露黑`() {
        val atLeft = wide.toggled(wide.rest, Offset(0f, 950f))
        assertEquals("左边缘", 0f, atLeft.center.x - wide.fitted.width * atLeft.scale / 2f, 0.01f)
    }

    // MARK: 双指与拖动

    @Test
    fun `双指缩放夹在 1 到 6 倍`() {
        val center = Offset(500f, 950f)
        assertEquals(6f, wide.transformed(wide.rest, center, Offset.Zero, 10f).scale, 0.001f)

        val shrunk = wide.transformed(wide.rest, center, Offset.Zero, 0.2f)
        assertEquals(1f, shrunk.scale, 0.001f)
        assertAt(500f, 950f, shrunk)
    }

    @Test
    fun `双指中间那一点跟着手指走`() {
        val zoomed = wide.transformed(wide.rest, centroid = Offset(300f, 950f), pan = Offset(40f, 0f), zoom = 3f)
        // 图上原来在 x=300 的点，离图中心 -200；放大 3 倍后离中心 -600，应该落在 340
        assertEquals(340f, zoomed.center.x - 600f, 0.01f)
    }

    @Test
    fun `放大后拖动到边为止`() {
        val zoomed = wide.transformed(wide.rest, Offset(500f, 950f), Offset.Zero, 5f)
        // 5000 × 2500：中心最多到 x = 2500（左边贴边）或 -1500（右边贴边），y = 1250 或 750
        assertAt(2500f, 1250f, wide.transformed(zoomed, Offset.Zero, Offset(9000f, 9000f), 1f))
        assertAt(-1500f, 750f, wide.transformed(zoomed, Offset.Zero, Offset(-9000f, -9000f), 1f))
    }

    @Test
    fun `比窗口小的方向拖不动`() {
        val zoomed = wide.transformed(wide.rest, Offset(500f, 950f), Offset.Zero, 2f)
        assertAt(700f, 950f, wide.transformed(zoomed, Offset.Zero, Offset(200f, 300f), 1f))
    }

    // MARK: 长出来与收回

    @Test
    fun `收回时正好盖住图条里的那张：铺满它，多出来的裁掉`() {
        val spot = ImageSpot(Rect(100f, 300f, 400f, 600f), corner = 12f)
        val landed = wide.over(spot)

        assertAt(250f, 450f, landed)
        assertEquals("按高铺满：300 / 500", 0.6f, landed.scale, 0.001f)
        assertEquals("宽 600 只露 300，左右各裁四分之一", 0.25f, landed.crop.x, 0.001f)
        assertEquals(0f, landed.crop.y, 0.001f)
        assertEquals("缩小后看起来还是 12", 12f, landed.corner * landed.scale, 0.001f)
    }

    @Test
    fun `动画两头就是起点和终点，中间在当中`() {
        val from = wide.over(ImageSpot(Rect(100f, 300f, 400f, 600f), corner = 12f))
        assertEquals(wide.rest, lerp(from, wide.rest, 1f))
        assertAt(375f, 700f, lerp(from, wide.rest, 0.5f))
        assertEquals(0.8f, lerp(from, wide.rest, 0.5f).scale, 0.001f)
    }

    @Test
    fun `上下拖：图跟手，越远越小，黑底越淡`() {
        val dragged = wide.dragged(Offset(10f, 220f), density = 2f)
        assertAt(510f, 1170f, dragged)
        assertEquals("拖了 110dp", 0.9f, dragged.scale, 0.001f)

        assertEquals(1f, backdropAt(0f), 0.001f)
        assertEquals(0.5f, backdropAt(-160f), 0.001f)
        assertEquals("不会全透明", 0.15f, backdropAt(900f), 0.001f)
    }

    @Test
    fun `拖得够远或甩得够快才收回，往回甩是反悔`() {
        assertTrue(isDismissed(drag = 100f, velocity = 0f))
        assertTrue("往上也行", isDismissed(drag = -100f, velocity = 0f))
        assertTrue("没拖多远但甩了一下", isDismissed(drag = 30f, velocity = 700f))
        assertFalse(isDismissed(drag = 50f, velocity = 0f))
        assertFalse("拖远了又往回甩", isDismissed(drag = 100f, velocity = -700f))
    }

    // MARK: 手势归谁

    private fun grip(fingers: Int = 1, x: Float = 0f, y: Float = 0f, isZoomed: Boolean = false, isBusy: Boolean = false) =
        gripOf(fingers, Offset(x, y), slop = 20f, isZoomed = isZoomed, isBusy = isBusy)

    @Test
    fun `没放大：左右滑翻页，上下拖收回，刚碰到还不算`() {
        assertEquals(null, grip(x = 10f, y = 10f))
        assertEquals(Grip.Pager, grip(x = 40f, y = 10f))
        assertEquals(Grip.Drag, grip(x = 10f, y = 40f))
        assertEquals("往上也是收回", Grip.Drag, grip(x = 10f, y = -40f))
    }

    @Test
    fun `双指和放大后的拖动都归缩放，翻页途中谁都不接`() {
        assertEquals("两指一落下就算", Grip.Transform, grip(fingers = 2))
        assertEquals(Grip.Transform, grip(x = 40f, isZoomed = true))
        assertEquals(Grip.Transform, grip(y = 40f, isZoomed = true))
        assertEquals(Grip.Pager, grip(y = 40f, isBusy = true))
        assertEquals(Grip.Pager, grip(fingers = 2, isBusy = true))
    }
}
