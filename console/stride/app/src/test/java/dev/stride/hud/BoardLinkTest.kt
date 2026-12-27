package dev.stride.hud

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class BoardLinkTest {
    private fun link(present: Boolean = true, permitted: Boolean = true, asking: Boolean = false,
                     up: Boolean = true, failed: Boolean = false, openFailed: Boolean = false) =
        BoardLink.of(present, permitted, asking, up, failed, openFailed)

    @Test fun `USB open failure stays distinct from startup and a silent board`() {
        val failure = link(up = false, openFailed = true)
        assertEquals(BoardLink.OPEN_FAILED, failure)
        assertFalse(failure.canStart)
        assertEquals(BoardLink.STARTING, link(up = false, openFailed = false))
        assertEquals(BoardLink.READY, link())
    }

    @Test fun `current USB availability takes precedence over a previous open error`() {
        assertEquals(BoardLink.MISSING, link(present = false, up = false, openFailed = true))
        assertEquals(BoardLink.PERMISSION, link(permitted = false, up = false, openFailed = true))
    }

    @Test fun `only a connected board can start`() {
        assertTrue(link().canStart)
        for (l in BoardLink.values()) assertEquals(l == BoardLink.READY, l.canStart)
    }

    @Test fun `permission refused is not a start, issue 5`() {
        assertEquals(BoardLink.PERMISSION, link(permitted = false, up = false))
        assertEquals(BoardLink.ASKING, link(permitted = false, asking = true, up = false))
    }

    @Test fun `a board that left after connecting cannot start`() {
        assertEquals(BoardLink.MISSING, link(present = false))
        assertFalse(link(permitted = false).canStart)
    }

    @Test fun `start-up in progress and start-up failed read differently`() {
        assertEquals(BoardLink.STARTING, link(up = false))
        assertEquals(BoardLink.SILENT, link(up = false, failed = true))
    }
}
