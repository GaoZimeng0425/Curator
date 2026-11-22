package dev.curator.reader.data

import android.content.Context
import androidx.datastore.preferences.core.edit
import androidx.datastore.preferences.core.stringPreferencesKey
import androidx.datastore.preferences.preferencesDataStore
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.map

private val Context.connectionDataStore by preferencesDataStore(name = "connection")

/**
 * 连接配置持久化（FR7.1）：host/port/token 三键；扫码写入与手动编辑同径，
 * clear() 即重置（回连接屏）。
 */
class ConnectionStore(private val context: Context) {
    private val hostKey = stringPreferencesKey("host")
    private val portKey = stringPreferencesKey("port")
    private val tokenKey = stringPreferencesKey("token")

    /** 已保存的连接；任一键缺失/非法 = 未配置（null → 连接屏） */
    val connection: Flow<ConnectionPayload?> = context.connectionDataStore.data.map { prefs ->
        val host = prefs[hostKey]
        val port = prefs[portKey]?.toIntOrNull()
        val token = prefs[tokenKey]
        if (host.isNullOrBlank() || port == null || port !in 1..65535 || token.isNullOrBlank()) {
            null
        } else {
            ConnectionPayload(v = 1, host = host, port = port, token = token)
        }
    }

    suspend fun current(): ConnectionPayload? = connection.first()

    suspend fun save(payload: ConnectionPayload) {
        context.connectionDataStore.edit { prefs ->
            prefs[hostKey] = payload.host
            prefs[portKey] = payload.port.toString()
            prefs[tokenKey] = payload.token
        }
    }

    suspend fun clear() {
        context.connectionDataStore.edit { it.clear() }
    }
}
