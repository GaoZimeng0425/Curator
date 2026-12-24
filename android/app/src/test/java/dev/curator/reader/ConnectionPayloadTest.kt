package dev.curator.reader

import dev.curator.reader.data.ConnectionPayload
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * QR 载荷解析契约（FR7.1）：与 macOS RemoteReadPairing.payload 同形；
 * 容错口径——任何坏输入返回 null 而非抛异常（UI 直接走手动粘贴回退）。
 */
class ConnectionPayloadTest {

    @Test
    fun `parses well-formed payload`() {
        val raw = """{"v":1,"host":"100.101.102.103","port":43181,"token":"a1b2c3d4"}"""
        val payload = ConnectionPayload.parse(raw)
        assertNotNull(payload)
        assertEquals("100.101.102.103", payload?.host)
        assertEquals(43181, payload?.port)
        assertEquals("a1b2c3d4", payload?.token)
    }

    @Test
    fun `tolerates unknown keys`() {
        val raw = """{"v":1,"host":"100.64.0.1","port":43181,"token":"t","extra":"future"}"""
        assertNotNull(ConnectionPayload.parse(raw))
    }

    @Test
    fun `returns null for malformed json`() {
        assertNull(ConnectionPayload.parse("not-json{{"))
        assertNull(ConnectionPayload.parse(""))
        assertNull(ConnectionPayload.parse("   "))
    }

    @Test
    fun `returns null for missing required fields`() {
        assertNull(ConnectionPayload.parse("""{"v":1,"host":"100.64.0.1"}"""))
        assertNull(ConnectionPayload.parse("""{"v":1,"port":43181,"token":"t"}"""))
        assertNull(ConnectionPayload.parse("""{"host":"100.64.0.1","port":43181,"token":"t"}"""))
    }

    @Test
    fun `returns null for unknown version`() {
        val raw = """{"v":2,"host":"100.64.0.1","port":43181,"token":"t"}"""
        assertNull("v != 1 拒绝配对（协议演进位）", ConnectionPayload.parse(raw))
    }

    @Test
    fun `returns null for invalid field values`() {
        assertNull(
            "host 不得为空",
            ConnectionPayload.parse("""{"v":1,"host":"","port":43181,"token":"t"}"""),
        )
        assertNull(
            "端口下界",
            ConnectionPayload.parse("""{"v":1,"host":"100.64.0.1","port":0,"token":"t"}"""),
        )
        assertNull(
            "端口上界",
            ConnectionPayload.parse("""{"v":1,"host":"100.64.0.1","port":65536,"token":"t"}"""),
        )
        assertNull(
            "token 不得为空",
            ConnectionPayload.parse("""{"v":1,"host":"100.64.0.1","port":43181,"token":""}"""),
        )
    }

    // —— FR6.2 明文收紧（2026-11-23 编排裁定；2026-12-19 随远程访问的网络放宽）：host 必须 ∈ Tailscale 段或私网段 ——
    // 网段表与 Mac 端 RemoteReadNetworkTests 是同一组用例（Mac 那边多 IPv6 与 IPv4-mapped），改网段要两边一起改。

    @Test
    fun `accepts tailnet CGNAT range boundaries`() {
        assertNotNull(
            "段下界 100.64.0.0",
            ConnectionPayload.parse("""{"v":1,"host":"100.64.0.0","port":43181,"token":"t"}"""),
        )
        assertNotNull(
            "段上界 100.127.255.255",
            ConnectionPayload.parse("""{"v":1,"host":"100.127.255.255","port":43181,"token":"t"}"""),
        )
    }

    @Test
    fun `accepts private IPv4 ranges for feilian`() {
        assertNotNull("10.0.0.0/8 下界", ConnectionPayload.parse("""{"v":1,"host":"10.0.0.0","port":43181,"token":"t"}"""))
        assertNotNull("10.0.0.0/8 上界", ConnectionPayload.parse("""{"v":1,"host":"10.255.255.255","port":43181,"token":"t"}"""))
        assertNotNull("172.16.0.0/12 下界", ConnectionPayload.parse("""{"v":1,"host":"172.16.0.1","port":43181,"token":"t"}"""))
        assertNotNull("172.16.0.0/12 上界", ConnectionPayload.parse("""{"v":1,"host":"172.31.255.255","port":43181,"token":"t"}"""))
        assertNotNull("192.168.0.0/16 下界", ConnectionPayload.parse("""{"v":1,"host":"192.168.0.1","port":43181,"token":"t"}"""))
        assertNotNull("192.168.0.0/16 上界", ConnectionPayload.parse("""{"v":1,"host":"192.168.255.255","port":43181,"token":"t"}"""))
        assertNotNull("飞连分给 Mac 的隧道地址", ConnectionPayload.parse("""{"v":1,"host":"192.168.56.114","port":43181,"token":"t"}"""))
        assertNotNull("局域网地址（同一个局域网里直连）", ConnectionPayload.parse("""{"v":1,"host":"172.28.96.235","port":43181,"token":"t"}"""))
    }

    @Test
    fun `rejects hosts outside both trusted ranges`() {
        assertNull(
            "Tailscale 段下界之外 100.63.255.255",
            ConnectionPayload.parse("""{"v":1,"host":"100.63.255.255","port":43181,"token":"t"}"""),
        )
        assertNull(
            "Tailscale 段上界之外 100.128.0.0",
            ConnectionPayload.parse("""{"v":1,"host":"100.128.0.0","port":43181,"token":"t"}"""),
        )
        assertNull(
            "172.16/12 下界之外 172.15.255.255",
            ConnectionPayload.parse("""{"v":1,"host":"172.15.255.255","port":43181,"token":"t"}"""),
        )
        assertNull(
            "172.16/12 上界之外 172.32.0.1",
            ConnectionPayload.parse("""{"v":1,"host":"172.32.0.1","port":43181,"token":"t"}"""),
        )
        assertNull(
            "192.168/16 之外 192.169.0.1",
            ConnectionPayload.parse("""{"v":1,"host":"192.169.0.1","port":43181,"token":"t"}"""),
        )
        assertNull(
            "公网 IPv4 不放行",
            ConnectionPayload.parse("""{"v":1,"host":"8.8.8.8","port":43181,"token":"t"}"""),
        )
        assertNull(
            "链路本地不放行",
            ConnectionPayload.parse("""{"v":1,"host":"169.254.136.73","port":43181,"token":"t"}"""),
        )
        assertNull(
            "回环不放行（手机上的回环不是 Mac）",
            ConnectionPayload.parse("""{"v":1,"host":"127.0.0.1","port":43181,"token":"t"}"""),
        )
        assertNull(
            "公网域名不放行",
            ConnectionPayload.parse("""{"v":1,"host":"example.com","port":43181,"token":"t"}"""),
        )
        assertNull(
            "IPv6 不放行",
            ConnectionPayload.parse("""{"v":1,"host":"fd7a::1","port":43181,"token":"t"}"""),
        )
        assertNull(
            "IPv6 的 Tailscale 段也不放行（配对地址只放 IPv4）",
            ConnectionPayload.parse("""{"v":1,"host":"fd7a:115c:a1e0::1","port":43181,"token":"t"}"""),
        )
    }

    @Test
    fun `rejects malformed IPv4 shapes as host`() {
        assertNull(
            "缺一段",
            ConnectionPayload.parse("""{"v":1,"host":"100.64.0","port":43181,"token":"t"}"""),
        )
        assertNull(
            "八位组越界",
            ConnectionPayload.parse("""{"v":1,"host":"100.64.0.256","port":43181,"token":"t"}"""),
        )
        assertNull(
            "前导零拒绝（形状歧义）",
            ConnectionPayload.parse("""{"v":1,"host":"100.064.0.1","port":43181,"token":"t"}"""),
        )
        assertNull(
            "非数字八位组",
            ConnectionPayload.parse("""{"v":1,"host":"100.64.0.a","port":43181,"token":"t"}"""),
        )
        assertNull(
            "带正负号不是八位组",
            ConnectionPayload.parse("""{"v":1,"host":"10.+1.2.3","port":43181,"token":"t"}"""),
        )
    }

    @Test
    fun `hostOutsideTrustedNetworks pinpoints range rejection for UI hint`() {
        assertEquals(
            "唯一拒因是 host 出信任网段 → 返回该 host（FR6.2 定点提示）",
            "8.8.8.8",
            ConnectionPayload.hostOutsideTrustedNetworks(
                """{"v":1,"host":"8.8.8.8","port":43181,"token":"t"}""",
            ),
        )
        assertNull(
            "坏 JSON 走通用文案",
            ConnectionPayload.hostOutsideTrustedNetworks("not-json{{"),
        )
        assertNull(
            "v 不认识不是 host 拒因",
            ConnectionPayload.hostOutsideTrustedNetworks(
                """{"v":2,"host":"8.8.8.8","port":43181,"token":"t"}""",
            ),
        )
        assertNull(
            "Tailscale 段内 host 无提示",
            ConnectionPayload.hostOutsideTrustedNetworks(
                """{"v":1,"host":"100.64.0.1","port":43181,"token":"t"}""",
            ),
        )
        assertNull(
            "私网 host 无提示（飞连方式的配对地址）",
            ConnectionPayload.hostOutsideTrustedNetworks(
                """{"v":1,"host":"192.168.1.2","port":43181,"token":"t"}""",
            ),
        )
    }

    // —— 连不上时的提示跟配对的 Mac 所在网段走（2026-12-19；同 remotesync 的链路） ——

    @Test
    fun `network follows the host range`() {
        assertEquals(
            ConnectionPayload.Network.Tailscale,
            ConnectionPayload(v = 1, host = "100.64.0.1", port = 1, token = "t").network,
        )
        assertEquals(
            "飞连分给 Mac 的隧道地址",
            ConnectionPayload.Network.Feilian,
            ConnectionPayload(v = 1, host = "192.168.56.114", port = 1, token = "t").network,
        )
        assertEquals(
            "局域网地址也算飞连这一路",
            ConnectionPayload.Network.Feilian,
            ConnectionPayload(v = 1, host = "172.28.96.235", port = 1, token = "t").network,
        )
    }

    @Test
    fun `unreachable message follows the network`() {
        val tailscale = ConnectionPayload(v = 1, host = "100.64.0.1", port = 1, token = "t")
        val feilian = ConnectionPayload(v = 1, host = "192.168.56.114", port = 1, token = "t")

        assertTrue(tailscale.unreachableMessage.contains("Tailscale"))
        assertFalse(tailscale.unreachableMessage.contains("重新扫码"))
        assertTrue(feilian.unreachableMessage.contains("飞连"))
        assertTrue("飞连重连后地址会变，要提示重新扫码", feilian.unreachableMessage.contains("重新扫码"))
    }

    @Test
    fun `range helpers agree with parse`() {
        assertTrue(ConnectionPayload.isTailnetIPv4("100.101.102.103"))
        assertFalse(ConnectionPayload.isTailnetIPv4("192.168.1.1"))
        assertTrue(ConnectionPayload.isPrivateIPv4("172.20.1.2"))
        assertFalse("CGNAT 段不是私网", ConnectionPayload.isPrivateIPv4("100.64.0.1"))
        assertTrue(ConnectionPayload.isAcceptableHost("100.64.0.1"))
        assertTrue(ConnectionPayload.isAcceptableHost("10.1.2.3"))
        assertFalse(ConnectionPayload.isAcceptableHost("100.63.255.255"))
        assertFalse(ConnectionPayload.isAcceptableHost("example.com"))
    }
}
