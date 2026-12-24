package dev.curator.reader.data

import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

/**
 * QR 配对载荷（FR7.1）：与 macOS 端 RemoteReadPairing.payload 同形 {v, host, port, token}。
 * v 不认识即拒绝（协议演进位）；手动粘贴回退走同一解析入口。
 *
 * 明文收紧（FR6.2 · 2026-11-23 编排裁定；2026-12-19 起随远程访问的网络放宽）：Android
 * networkSecurityConfig **不支持 CIDR 网段**，静态 XML 白名单做不到按网段放行——改为此处代码级
 * 强制：host 必须是 **Tailscale 网段或私网段**里的合法 IPv4（Mac 设置里的「连接方式」选哪种，
 * 二维码里就是那种网的地址：Tailscale = 100.64.0.0/10；飞连 = 10/8、172.16/12、192.168/16，
 * 同一个局域网里直连也是这些网段），范围外返回 null（UI 经 [hostOutsideTrustedNetworks]
 * 呈现定点提示）。手机端是纯客户端、没有接收面，所以不设连接方式，两种网的地址都认。
 * 全局 cleartext 保留（原文页 https 直访不受影响）——取舍记录见 AndroidManifest 注释与 code-summary。
 */
@Serializable
data class ConnectionPayload(
    val v: Int,
    val host: String,
    val port: Int,
    val token: String,
) {
    /** 配对的 Mac 在哪种网上——按 host 所在网段判，不另设开关 */
    val network: Network get() = if (isTailnetIPv4(host)) Network.Tailscale else Network.Feilian

    /** 连不上 Mac 时该说的那句：原因跟网走（同 remotesync 的链路） */
    val unreachableMessage: String
        get() = when (network) {
            Network.Tailscale -> "无法连接 Curator——请确认 Mac 在线且两台设备都在 Tailscale 网络"
            Network.Feilian ->
                "无法连接 Curator——请确认 Mac 在线，且手机与 Mac 都连着飞连（或在同一个局域网）。" +
                    "Mac 重新连过飞连后地址会变，变了要重新扫码"
        }

    enum class Network { Tailscale, Feilian }

    companion object {
        private val json = Json { ignoreUnknownKeys = true }

        /** 容错解析：坏 JSON / 缺字段 / 版本不认识 / 字段非法 / host 出信任网段 → null（不抛异常，UI 直接给可读错误） */
        fun parse(raw: String): ConnectionPayload? {
            if (raw.isBlank()) return null
            val decoded = runCatching { json.decodeFromString<ConnectionPayload>(raw) }.getOrNull()
                ?: return null
            return decoded.takeIf { isValid(it) }
        }

        /**
         * 定点提示（FR6.2）：parse 失败且唯一拒因是 host 出信任网段时返回该 host，
         * UI 借此呈现「仅允许 Tailscale 网段或私网地址」；其余失败路径返回 null（走通用文案）。
         */
        fun hostOutsideTrustedNetworks(raw: String): String? {
            val decoded = runCatching { json.decodeFromString<ConnectionPayload>(raw) }.getOrNull()
                ?: return null
            return if (
                decoded.v == 1 && decoded.port in 1..65535 &&
                decoded.token.isNotBlank() && !isAcceptableHost(decoded.host)
            ) decoded.host else null
        }

        private fun isValid(p: ConnectionPayload): Boolean =
            p.v == 1 && isAcceptableHost(p.host) && p.port in 1..65535 && p.token.isNotBlank()

        /** 两种网的地址都认：Tailscale 网段，或私网 IPv4（与 Mac 端 RemoteReadNetwork 的两种准入同一组网段） */
        fun isAcceptableHost(host: String): Boolean = isTailnetIPv4(host) || isPrivateIPv4(host)

        /**
         * 100.64.0.0/10（CGNAT 段，Tailscale 地址专属）：100.64.0.0 – 100.127.255.255。
         * 纯函数形状判断：非点分四段、越界八位组、前导零（如 100.064.0.1）一律 false。
         */
        fun isTailnetIPv4(host: String): Boolean {
            val octets = dottedQuad(host) ?: return false
            return octets[0] == 100 && octets[1] in 64..127
        }

        /**
         * 私网 IPv4：10.0.0.0/8、172.16.0.0/12、192.168.0.0/16——飞连分给设备的地址、局域网地址都在
         * 这里面（与 remotesync 的飞连准入同一组网段）。形状判断同 [isTailnetIPv4]。
         */
        fun isPrivateIPv4(host: String): Boolean {
            val octets = dottedQuad(host) ?: return false
            return octets[0] == 10 ||
                (octets[0] == 172 && octets[1] in 16..31) ||
                (octets[0] == 192 && octets[1] == 168)
        }

        /** 严格的点分四段：缺段、越界八位组、前导零、非数字（含正负号）一律 null */
        private fun dottedQuad(host: String): IntArray? {
            val parts = host.split(".")
            if (parts.size != 4) return null
            val octets = IntArray(4)
            for (index in parts.indices) {
                val part = parts[index]
                if (part.isEmpty() || part.length > 3 || part.any { it !in '0'..'9' }) return null
                if (part.length > 1 && part[0] == '0') return null
                val value = part.toIntOrNull() ?: return null
                if (value !in 0..255) return null
                octets[index] = value
            }
            return octets
        }
    }
}
