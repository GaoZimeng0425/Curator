package dev.curator.reader.data

import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * ThemeMode 解析契约（DESIGN-MOBILE v1.2 修订 4）：DataStore 只存三值
 * system|light|dark；未知/缺失一律回 System（默认跟随系统），不抛异常。
 */
class ThemeStoreTest {

    @Test
    fun `parses the three persisted values`() {
        assertEquals(ThemeMode.System, ThemeMode.fromRaw("system"))
        assertEquals(ThemeMode.Light, ThemeMode.fromRaw("light"))
        assertEquals(ThemeMode.Dark, ThemeMode.fromRaw("dark"))
    }

    @Test
    fun `falls back to system for unknown or null value`() {
        assertEquals(ThemeMode.System, ThemeMode.fromRaw("bogus"))
        assertEquals(ThemeMode.System, ThemeMode.fromRaw(null))
        assertEquals(ThemeMode.System, ThemeMode.fromRaw(""))
    }

    @Test
    fun `round-trips raw value for every mode`() {
        for (mode in ThemeMode.entries) {
            assertEquals(mode, ThemeMode.fromRaw(mode.raw))
        }
    }
}
