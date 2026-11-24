package dev.curator.reader.data

import android.content.Context
import androidx.datastore.preferences.core.edit
import androidx.datastore.preferences.core.stringPreferencesKey
import androidx.datastore.preferences.preferencesDataStore
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.map

private val Context.settingsDataStore by preferencesDataStore(name = "settings")

/**
 * 主题模式（DESIGN-MOBILE v1.2 修订 4）：system|light|dark 三值，默认跟随系统。
 */
enum class ThemeMode(val raw: String) {
    System("system"),
    Light("light"),
    Dark("dark");

    companion object {
        /** 容错解析（纯函数）：未知/缺失值回 System，不抛异常——口径同 ConnectionStore。 */
        fun fromRaw(raw: String?): ThemeMode = entries.firstOrNull { it.raw == raw } ?: System
    }
}

/**
 * 主题偏好持久化（DESIGN-MOBILE v1.2 修订 4）：DataStore key `theme`，
 * 值域 "system"|"light"|"dark"，默认 system；UI 经 AppViewModel.themeMode 读写。
 */
class ThemeStore(private val context: Context) {
    private val themeKey = stringPreferencesKey("theme")

    val mode: Flow<ThemeMode> = context.settingsDataStore.data.map { prefs ->
        ThemeMode.fromRaw(prefs[themeKey])
    }

    suspend fun current(): ThemeMode = mode.first()

    suspend fun set(mode: ThemeMode) {
        context.settingsDataStore.edit { it[themeKey] = mode.raw }
    }
}
