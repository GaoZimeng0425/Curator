package dev.curator.reader.ui.common

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.ZoneOffset

/** 与 Mac 同一套时间分节与行内时间（2026-12-01：用户要求手机与 Mac 统一样式和布局） */
class TimeLabelsTest {
    private val zone = ZoneOffset.UTC
    private val today = LocalDate.of(2026, 12, 1)

    private fun at(y: Int, m: Int, d: Int, h: Int = 9, min: Int = 5): Long =
        LocalDateTime.of(y, m, d, h, min).toEpochSecond(zone)

    @Test fun `行内时间：今天昨天是钟点，七天内是星期，更早是月日`() {
        assertEquals("09:05", cardDateLabel(at(2026, 12, 1), today, zone))
        assertEquals("21:30", cardDateLabel(at(2026, 11, 30, 21, 30), today, zone))
        assertEquals("周三", cardDateLabel(at(2026, 11, 25), today, zone))
        assertEquals("11/3", cardDateLabel(at(2026, 11, 3), today, zone))
        assertEquals("往年同样只给月日（年份在分节标题里）", "5/9", cardDateLabel(at(2025, 5, 9), today, zone))
    }

    @Test fun `分节：由近到远，今年按月、往年按年，节内保持顺序`() {
        val items = listOf(
            at(2026, 12, 1),
            at(2026, 11, 30),
            at(2026, 11, 28),
            at(2026, 11, 10),
            at(2026, 3, 2),
            at(2025, 7, 1),
            at(2026, 12, 1, 8, 0),
        )

        val bands = timeBands(items, { it }, today, zone)

        assertEquals(listOf("今天", "昨天", "过去 7 天", "过去 30 天", "3月", "2025年"), bands.map { it.first.title })
        assertEquals(listOf(at(2026, 12, 1), at(2026, 12, 1, 8, 0)), bands.first().second)
    }

    @Test fun `目录标签`() {
        assertEquals("待整理", directoryLabel("_inbox"))
        assertEquals("根目录", directoryLabel(""))
        assertEquals("AI / 智能体框架", directoryLabel("AI/智能体框架"))
        assertNull(directoryLabel(null))
    }
}
