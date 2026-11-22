package dev.curator.reader

import dev.curator.reader.data.Pagination
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * 分页游标边界（FR1.3 客户端口径）：滚动加载「取下一页」判定的唯一来源。
 */
class PaginationTest {

    @Test
    fun `has more while page below total`() {
        assertTrue(Pagination.hasMore(1, 3))
        assertTrue(Pagination.hasMore(2, 3))
    }

    @Test
    fun `no more at last page`() {
        assertFalse(Pagination.hasMore(3, 3))
    }

    @Test
    fun `empty list has no next page`() {
        assertFalse("totalPages=0 恒无下一页", Pagination.hasMore(1, 0))
    }

    @Test
    fun `next page increments by one`() {
        assertEquals(2, Pagination.nextPage(1))
        assertEquals(4, Pagination.nextPage(3))
    }
}
