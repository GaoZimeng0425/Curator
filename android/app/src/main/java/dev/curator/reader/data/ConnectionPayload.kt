package dev.curator.reader.data

import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

/**
 * QR 配对载荷（FR7.1）：与 macOS 端 RemoteReadPairing.payload 同形 {v, host, port, token}。
 * v 不认识即拒绝（协议演进位）；手动粘贴回退走同一解析入口。
 *
 * 明文收紧（FR6.2 · 2026-11-23 编排裁定）：Android networkSecurityConfig
 * **不支持 CIDR 网段**，静态 XML 白名单做不到「只放行 100.64.0.0/10」——改为
 * 此处代码级强制：host 必须是 100.64.0.0–100.127.255.255 内的合法 IPv4
 * （Tailscale CGNAT 段），范围外返回 null（UI 经 hostOutsideTailnet 呈现
 * 「仅允许 Tailscale 网段地址」）。全局 cleartext 保留（原文页 https 直访
 * 不受影响）——取舍记录见 AndroidManifest 注释与 code-summary。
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

        /** 容错解析：坏 JSON / 缺字段 / 版本不认识 / 字段非法 / host 出尾网段 → null（不抛异常，UI 直接给可读错误） */
        fun parse(raw: String): ConnectionPayload? {
            if (raw.isBlank()) return null
            val decoded = runCatching { json.decodeFromString<ConnectionPayload>(raw) }.getOrNull()
                ?: return null
            return decoded.takeIf { isValid(it) }
        }

        /**
         * 定点提示（FR6.2）：parse 失败且唯一拒因是 host 出 CGNAT 段时返回该 host，
         * UI 借此呈现「仅允许 Tailscale 网段地址」；其余失败路径返回 null（走通用文案）。
         */
        fun hostOutsideTailnet(raw: String): String? {
            val decoded = runCatching { json.decodeFromString<ConnectionPayload>(raw) }.getOrNull()
                ?: return null
            return if (
                decoded.v == 1 && decoded.port in 1..65535 &&
                decoded.token.isNotBlank() && !isTailnetIPv4(decoded.host)
            ) decoded.host else null
        }

        private fun isValid(p: ConnectionPayload): Boolean =
            p.v == 1 && isTailnetIPv4(p.host) && p.port in 1..65535 && p.token.isNotBlank()

        /**
         * 100.64.0.0/10（CGNAT 段，Tailscale 地址专属）：100.64.0.0 – 100.127.255.255。
         * 纯函数形状判断：非点分四段、越界八位组、前导零（如 100.064.0.1）一律 false。
         */
        fun isTailnetIPv4(host: String): Boolean {
            val parts = host.split(".")
            if (parts.size != 4) return false
            val octets = IntArray(4)
            for (index in parts.indices) {
                val part = parts[index]
                if (part.isEmpty() || part.length > 3) return false
                if (part.length > 1 && part[0] == '0') return false
                val value = part.toIntOrNull() ?: return false
                if (value !in 0..255) return false
                octets[index] = value
            }
            return octets[0] == 100 && octets[1] in 64..127
        }
    }
}
