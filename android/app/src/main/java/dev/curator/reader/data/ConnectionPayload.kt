package dev.curator.reader.data

import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

/**
 * QR 配对载荷（FR7.1）：与 macOS 端 RemoteReadPairing.payload 同形 {v, host, port, token}。
 * v 不认识即拒绝（协议演进位）；手动粘贴回退走同一解析入口。
 */
@Serializable
data class ConnectionPayload(
    val v: Int,
    val host: String,
    val port: Int,
    val token: String,
) {
    companion object {
        private val json = Json { ignoreUnknownKeys = true }

        /** 容错解析：坏 JSON / 缺字段 / 版本不认识 / 字段非法 → null（不抛异常，UI 直接给可读错误） */
        fun parse(raw: String): ConnectionPayload? {
            if (raw.isBlank()) return null
            val decoded = runCatching { json.decodeFromString<ConnectionPayload>(raw) }.getOrNull()
                ?: return null
            return decoded.takeIf {
                it.v == 1 && it.host.isNotBlank() && it.port in 1..65535 && it.token.isNotBlank()
            }
        }
    }
}
