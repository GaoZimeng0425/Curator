package dev.curator.reader

import dev.curator.reader.data.ConnectionPayload
import dev.curator.reader.data.PairingInput
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * 配对码读出来是什么（FR7.1/FR6.2）。码的格式由 remote-link 自己的用例管，
 * 这里只管 Curator 的规矩：放行哪些地址，读不了时分得清原因。
 */
class ConnectionPayloadTest {
    private fun code(host: String, hosts: String? = null) =
        """{"v":1,"host":"$host","port":43181,"token":"t"${hosts?.let { ""","hosts":[$it]""" }.orEmpty()}}"""

    private fun ready(raw: String): ConnectionPayload {
        val input = ConnectionPayload.read(raw)
        assertTrue("应当读得出来，实际 $input", input is PairingInput.Ready)
        return (input as PairingInput.Ready).payload
    }

    @Test
    fun `reads the code from an older Mac`() {
        val payload = ready("""{"v":1,"host":"100.101.102.103","port":43181,"token":"a1b2c3d4"}""")
        assertEquals(ConnectionPayload(1, "100.101.102.103", 43181, "a1b2c3d4"), payload)
    }

    @Test
    fun `keeps every private address in order`() {
        val payload = ready(code("100.64.1.8", """"100.64.1.8:43181","192.168.77.4:43181","172.20.8.2:43181""""))
        assertEquals("100.64.1.8", payload.host)
        assertEquals(listOf("192.168.77.4:43181", "172.20.8.2:43181"), payload.others.map { it.toString() })
    }

    /** 明文 http 只许去私网：公网地址、域名、回环从清单里去掉，IPv6 现在也不收 */
    @Test
    fun `drops addresses outside private networks`() {
        val payload = ready(code("8.8.8.8", """"8.8.8.8:43181","example.com:43181","127.0.0.1:43181","[fd7a::1]:43181","192.168.1.2:43181""""))
        assertEquals("192.168.1.2", payload.host)
        assertTrue(payload.others.isEmpty())
    }

    @Test
    fun `says which address was refused when none is private`() {
        listOf("100.63.255.255", "100.128.0.0", "172.32.0.1", "example.com", "127.0.0.1").forEach { host ->
            assertEquals(PairingInput.ForeignHost(host), ConnectionPayload.read(code(host)))
        }
    }

    @Test
    fun `tells a newer code from garbage`() {
        assertEquals(PairingInput.NewerVersion, ConnectionPayload.read("""{"v":2,"host":"100.64.0.1","port":43181,"token":"t"}"""))
        listOf("", "   ", "not-json{{", """{"v":1,"host":"100.64.0.1"}""", code("")).forEach { raw ->
            assertEquals(raw, PairingInput.Unreadable, ConnectionPayload.read(raw))
        }
    }

    @Test
    fun `moving puts the new address first and keeps the rest`() {
        val payload = ready(code("100.64.1.8", """"100.64.1.8:43181","192.168.77.4:43181","172.20.8.2:43181""""))
        val moved = payload.movedTo(payload.others[1])
        assertEquals(listOf("172.20.8.2:43181", "100.64.1.8:43181", "192.168.77.4:43181"), moved.endpoints.map { it.toString() })
        assertEquals("t", moved.token)
        assertTrue("换地址不算换配对", moved.isSamePairing(payload))
        assertFalse("Mac 换了地址重扫的码不是同一份", ready(code("100.64.1.9")).isSamePairing(payload))
        assertFalse(payload.copy(token = "new").isSamePairing(payload))
    }
}
