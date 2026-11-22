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
}
