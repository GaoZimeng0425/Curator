package dev.curator.reader

import dev.curator.reader.data.ConnectionPayload
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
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

    // —— FR6.2 明文收紧（2026-11-23 编排裁定）：host 必须 ∈ 100.64.0.0/10（CGNAT 段） ——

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
    fun `rejects hosts outside the tailnet CGNAT range`() {
        assertNull(
            "段下界之外 100.63.255.255",
            ConnectionPayload.parse("""{"v":1,"host":"100.63.255.255","port":43181,"token":"t"}"""),
        )
        assertNull(
            "段上界之外 100.128.0.0",
            ConnectionPayload.parse("""{"v":1,"host":"100.128.0.0","port":43181,"token":"t"}"""),
        )
        assertNull(
            "局域网地址不放行",
            ConnectionPayload.parse("""{"v":1,"host":"192.168.1.2","port":43181,"token":"t"}"""),
        )
        assertNull(
            "公网域名不放行",
            ConnectionPayload.parse("""{"v":1,"host":"example.com","port":43181,"token":"t"}"""),
        )
        assertNull(
            "IPv6 不放行",
            ConnectionPayload.parse("""{"v":1,"host":"fd7a::1","port":43181,"token":"t"}"""),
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
    }

    @Test
    fun `hostOutsideTailnet pinpoints range rejection for UI hint`() {
        assertEquals(
            "唯一拒因是 host 出段 → 返回该 host（FR6.2 定点提示）",
            "192.168.1.2",
            ConnectionPayload.hostOutsideTailnet(
                """{"v":1,"host":"192.168.1.2","port":43181,"token":"t"}""",
            ),
        )
        assertNull(
            "坏 JSON 走通用文案",
            ConnectionPayload.hostOutsideTailnet("not-json{{"),
        )
        assertNull(
            "v 不认识不是 host 拒因",
            ConnectionPayload.hostOutsideTailnet(
                """{"v":2,"host":"192.168.1.2","port":43181,"token":"t"}""",
            ),
        )
        assertNull(
            "段内 host 无提示",
            ConnectionPayload.hostOutsideTailnet(
                """{"v":1,"host":"100.64.0.1","port":43181,"token":"t"}""",
            ),
        )
    }
}
