package dev.curator.reader.ui.source

import dev.curator.reader.data.LibraryError
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * 每条各记各的收藏状态（2026-12-01）：此前只记最近一条——A 还没收完就去收 B，A 之后失败了没有任何提示。
 */
class CaptureLedgerTest {
    private val failure = SourceCaptureState.Failed(LibraryError.Unreachable(RuntimeException("断网")))

    @Test fun `前一条的失败不被后一条盖掉`() {
        var captures = CaptureLedger.record(emptyMap(), "a", SourceCaptureState.InProgress)
        captures = CaptureLedger.record(captures, "b", SourceCaptureState.InProgress)
        captures = CaptureLedger.record(captures, "a", failure)
        captures = CaptureLedger.record(captures, "b", SourceCaptureState.Done(existing = false))

        assertEquals(failure, CaptureLedger.stateOf(captures, "a"))
        assertEquals(SourceCaptureState.Done(existing = false), CaptureLedger.stateOf(captures, "b"))
        assertEquals(SourceCaptureState.Idle, CaptureLedger.stateOf(captures, "c"))
    }

    @Test fun `重新点开时失败与进行中留着、做成了的清掉`() {
        val captures = mapOf(
            "a" to failure,
            "b" to SourceCaptureState.Done(existing = true),
            "c" to SourceCaptureState.InProgress,
        )

        assertEquals(failure, CaptureLedger.stateOf(CaptureLedger.reopened(captures, "a"), "a"))
        assertEquals(SourceCaptureState.Idle, CaptureLedger.stateOf(CaptureLedger.reopened(captures, "b"), "b"))
        assertEquals(SourceCaptureState.InProgress, CaptureLedger.stateOf(CaptureLedger.reopened(captures, "c"), "c"))
        assertEquals("不改入参", 3, captures.size)
    }

    @Test fun `列表行的签`() {
        assertEquals("收藏中…", CaptureLedger.rowTagOf(SourceCaptureState.InProgress))
        assertEquals("收藏失败", CaptureLedger.rowTagOf(failure))
        assertNull(CaptureLedger.rowTagOf(SourceCaptureState.Done(existing = false)))
        assertNull(CaptureLedger.rowTagOf(SourceCaptureState.Idle))
    }
}
