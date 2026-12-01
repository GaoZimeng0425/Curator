package dev.curator.reader.ui.common

import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId

/*
 * 时间分节与行内时间（2026-12-01：与 Mac 统一——WikiQuery.timeBands / cardDateLabel 的同一套口径）。
 * 分节：今天 / 昨天 / 过去 7 天 / 过去 30 天 / 今年按月「11月」/ 往年按年「2025年」，由近到远。
 * 行内时间只补分节标题没说的那一截：今天、昨天 → 「14:20」；过去 7 天 → 「周二」；更早 → 「11/3」。
 * 只按日历日比较；未来日期按今天算。
 */

private val weekdayNames = listOf("周一", "周二", "周三", "周四", "周五", "周六", "周日")

/** 行内时间（左侧时间列） */
fun cardDateLabel(epochSeconds: Long, today: LocalDate = LocalDate.now(), zone: ZoneId = ZoneId.systemDefault()): String {
    val dateTime = Instant.ofEpochSecond(epochSeconds).atZone(zone)
    val date = dateTime.toLocalDate()
    return when {
        !date.isBefore(today.minusDays(1)) -> "%02d:%02d".format(dateTime.hour, dateTime.minute)
        !date.isBefore(today.minusDays(7)) -> weekdayNames[dateTime.dayOfWeek.value - 1]
        else -> "${date.monthValue}/${date.dayOfMonth}"
    }
}

/** 一个时间分节：标题 + 起点（排序用） */
data class TimeBand(val title: String, val start: LocalDate)

/** 时间分节（纯函数）：节序由近到远，节内保持输入顺序，空节省略 */
fun <T> timeBands(
    items: List<T>,
    epochSecondsOf: (T) -> Long,
    today: LocalDate = LocalDate.now(),
    zone: ZoneId = ZoneId.systemDefault(),
): List<Pair<TimeBand, List<T>>> {
    val relative = listOf(
        TimeBand("今天", today),
        TimeBand("昨天", today.minusDays(1)),
        TimeBand("过去 7 天", today.minusDays(7)),
        TimeBand("过去 30 天", today.minusDays(30)),
    )
    fun bandOf(date: LocalDate): TimeBand {
        relative.firstOrNull { !date.isBefore(it.start) }?.let { return it }
        return if (date.year == today.year) {
            TimeBand("${date.monthValue}月", date.withDayOfMonth(1))
        } else {
            TimeBand("${date.year}年", date.withDayOfYear(1))
        }
    }
    val buckets = linkedMapOf<TimeBand, MutableList<T>>()
    for (item in items) {
        val date = Instant.ofEpochSecond(epochSecondsOf(item)).atZone(zone).toLocalDate()
        buckets.getOrPut(bandOf(date)) { mutableListOf() }.add(item)
    }
    return buckets.entries.sortedByDescending { it.key.start }.map { it.key to it.value.toList() }
}

/** 列表行里的目录：待整理 / 根目录 / 「AI / 智能体框架」 */
fun directoryLabel(dir: String?): String? = when {
    dir == null -> null
    dir == "_inbox" -> "待整理"
    dir.isEmpty() -> "根目录"
    else -> dir.replace("/", " / ")
}
