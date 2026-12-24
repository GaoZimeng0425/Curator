package dev.curator.reader.data

import android.content.Context
import androidx.datastore.preferences.core.MutablePreferences
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.core.edit
import androidx.datastore.preferences.core.stringPreferencesKey
import androidx.datastore.preferences.preferencesDataStore
import dev.local.remotelink.core.Endpoint
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.map

private val Context.connectionDataStore by preferencesDataStore(name = "connection")

/**
 * 连接配置持久化（FR7.1）：现在用的 host/port、token，加上 Mac 在别的网上的地址；扫码写入与手动编辑同径，
 * clear() 即重置（回连接屏）。
 */
class ConnectionStore(private val context: Context) {
    private val hostKey = stringPreferencesKey("host")
    private val portKey = stringPreferencesKey("port")
    private val tokenKey = stringPreferencesKey("token")

    /** 一行一个 host:port。换成 remote-link 之前存的没有这个键，等于没有别的地址 */
    private val othersKey = stringPreferencesKey("others")

    /** 已保存的连接；任一键缺失/非法 = 未配置（null → 连接屏） */
    val connection: Flow<ConnectionPayload?> = context.connectionDataStore.data.map(::read)

    private fun read(prefs: Preferences): ConnectionPayload? {
        val host = prefs[hostKey]
        val port = prefs[portKey]?.toIntOrNull()
        val token = prefs[tokenKey]
        if (host.isNullOrBlank() || port == null || port !in 1..65535 || token.isNullOrBlank()) return null
        val others = prefs[othersKey].orEmpty().lines().mapNotNull(Endpoint::parse)
        return ConnectionPayload(v = 1, host = host, port = port, token = token, others = others)
    }

    suspend fun current(): ConnectionPayload? = connection.first()

    suspend fun save(payload: ConnectionPayload) {
        context.connectionDataStore.edit { write(it, payload) }
    }

    /** 同一份配对换了地址。存着的已经不是这一份（刚扫了新码、刚重置）就不写 */
    suspend fun saveMove(payload: ConnectionPayload) {
        context.connectionDataStore.edit { if (payload.isSamePairing(read(it))) write(it, payload) }
    }

    private fun write(prefs: MutablePreferences, payload: ConnectionPayload) {
        prefs[hostKey] = payload.host
        prefs[portKey] = payload.port.toString()
        prefs[tokenKey] = payload.token
        prefs[othersKey] = payload.others.joinToString("\n")
    }

    suspend fun clear() {
        context.connectionDataStore.edit { it.clear() }
    }
}
