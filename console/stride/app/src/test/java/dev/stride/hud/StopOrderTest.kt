package dev.stride.hud

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Test

class StopOrderTest {
    private val mode = FitPro.Field.WORKOUT_MODE
    private val pause = mapOf(mode to FitPro.Mode.PAUSE.toDouble())
    private val stop = StopOrder(3)
    private val queue = Pending()

    /** What the poll loop would send next. */
    private fun send(moving: Boolean = false) = stop.next(moving, false) ?: queue.next

    @Test fun `fan or incline straight after a stop waits behind it`() {
        for (press in listOf(FitPro.Field.FAN_STATE to 1.0, FitPro.Field.GRADE to 2.0)) {
            stop.give(); queue.next = mapOf(press)
            val first = send()
            assertEquals(pause, first)
            stop.landed(first)
            assertEquals("the press still goes", mapOf(press), send())
        }
    }

    @Test fun `a lost frame does not spend the stop`() {
        stop.give()
        repeat(50) { assertEquals(pause, send()) }
    }

    @Test fun `a refused stop is repeated, then left to the safety check`() {
        stop.give()
        repeat(3) { assertFalse(stop.refused(send())) }
        assertTrue(stop.refused(send()))
        assertNull(send())
    }

    @Test fun `an answer to an older stop does not settle a newer one`() {
        stop.give(); val old = send()
        stop.give()
        stop.landed(old)
        assertNotNull(send())
        assertFalse(stop.refused(old))
    }

    @Test fun `resuming ends the stop`() {
        stop.give(); queue.next = mapOf(mode to FitPro.Mode.RUNNING.toDouble())
        assertSame(queue.next, send(moving = true))
        assertNull(stop.next(false, false))
    }

    @Test fun `a board already paused is not asked again`() {
        stop.give()
        assertNull(stop.next(false, true))
        assertNull(stop.next(false, false))
    }

    @Test fun `nothing that drives the belt gets through without a workout`() {
        for (m in listOf(FitPro.Mode.RUNNING, FitPro.Mode.WARM_UP, FitPro.Mode.RESUME))
            assertNull(StopOrder.withoutBelt(mapOf(mode to m.toDouble(), FitPro.Field.KPH to 3.0)))
        val tidy = mapOf(mode to FitPro.Mode.IDLE.toDouble(), FitPro.Field.GRADE to 0.0, FitPro.Field.KPH to 0.0)
        assertEquals(tidy, StopOrder.withoutBelt(tidy))
    }
}
