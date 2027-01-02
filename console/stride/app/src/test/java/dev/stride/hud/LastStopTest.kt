package dev.stride.hud

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class LastStopTest {
    @Test fun `a Gen 7 board is told PAUSED`() {
        // Channel 2, WRITE, six bytes: feature 602, then 5.0 as a float.
        val want = byteArrayOf(0x02, 0x02, 0x06, 0x5A, 0x02, 0x00, 0x00, 0xA0.toByte(), 0x40, 0x00)
        assertArrayEquals(want, LastStop.frame(fitPro2 = true, deviceId = 4))
    }

    @Test fun `an older board is told PAUSE and nothing else`() {
        val f = LastStop.frame(fitPro2 = false, deviceId = 4)
        assertArrayEquals(
            FitPro.readWrite(4, emptyList(), mapOf(FitPro.Field.WORKOUT_MODE to FitPro.Mode.PAUSE.toDouble())), f)
        assertEquals(4.toByte(), f[0])
    }

    @Test fun `it is said twice`() {
        var n = 0
        assertTrue(LastStop.send { n++; true })
        assertEquals(LastStop.TIMES, n)
    }

    @Test fun `a write that fails is tried again`() {
        var n = 0
        assertTrue(LastStop.send { n++; n > 2 })
        assertEquals(4, n)
    }

    @Test fun `a board that is gone does not hold things up`() {
        var n = 0
        assertFalse(LastStop.send { n++; false })
        assertEquals(4, n)
    }
}
