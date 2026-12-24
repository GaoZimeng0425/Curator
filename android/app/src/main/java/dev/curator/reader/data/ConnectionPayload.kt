package dev.curator.reader.data

import dev.local.remotelink.core.Endpoint
import dev.local.remotelink.core.NetAddress
import dev.local.remotelink.core.PairingCode
import dev.local.remotelink.core.PrivateTunnelNetwork
import dev.local.remotelink.core.TailscaleNetwork

/**
 * 一份配对（FR7.1）。host/port 是现在用的那个地址，请求和图片网址都用它；
 * others 是 Mac 在别的网上的地址，按优先级排，现在这个连不上时换过去（PairedRoute）。
 */
data class ConnectionPayload(
    val v: Int,
    val host: String,
    val port: Int,
    val token: String,
    val others: List<Endpoint> = emptyList(),
) {
    /** 现在用的排第一 */
    val endpoints: List<Endpoint> get() = listOfNotNull(Endpoint.of(host, port)) + others

    fun movedTo(endpoint: Endpoint): ConnectionPayload =
        copy(host = endpoint.host, port = endpoint.port, others = endpoints - endpoint)

    /** 同一份配对：token 和那几个地址都一样，只是现在用的可能不是同一个 */
    fun isSamePairing(other: ConnectionPayload?): Boolean =
        other?.token == token && other.endpoints.toSet() == endpoints.toSet()

    companion object {
        /**
         * 读配对码，扫码和手动粘贴同一入口。码的格式在 remote-link。
         *
         * 明文收紧（FR6.2）：networkSecurityConfig 不支持 CIDR 网段，静态 XML 做不到「只放行私网」，
         * 所以在这里拦：只留 Tailscale 网段和私网 IPv4，公网地址、域名、回环一个都不留。
         */
        fun read(raw: String): PairingInput = when (val outcome = PairingCode.decode(raw)) {
            PairingCode.Outcome.NewerVersion -> PairingInput.NewerVersion
            PairingCode.Outcome.NotPairingCode -> PairingInput.Unreadable
            is PairingCode.Outcome.Ok -> {
                val (allowed, foreign) = outcome.pairing.endpoints.partition(::isPrivate)
                allowed.firstOrNull()?.let {
                    PairingInput.Ready(ConnectionPayload(1, it.host, it.port, outcome.pairing.token, allowed.drop(1)))
                } ?: PairingInput.ForeignHost(foreign.first().host)
            }
        }

        private fun isPrivate(endpoint: Endpoint): Boolean {
            val address = NetAddress.parse(endpoint.host) ?: return false
            return address.isIPv4 && !address.isLoopback &&
                (TailscaleNetwork.admits(address) || PrivateTunnelNetwork.admits(address))
        }
    }
}

/** 扫到或粘贴的内容读出来是什么 */
sealed interface PairingInput {
    data class Ready(val payload: ConnectionPayload) : PairingInput

    /** Mac 上的 Curator 比手机 App 新 */
    data object NewerVersion : PairingInput

    /** 是配对码，但里面没有一个私网地址 */
    data class ForeignHost(val host: String) : PairingInput
    data object Unreadable : PairingInput
}
