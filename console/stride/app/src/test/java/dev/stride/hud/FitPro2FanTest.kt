package dev.stride.hud

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** The fan tile on a FitPro 2 board: what is sent, and following the board. */
class FitPro2FanTest {

    @Test fun `the tile's four levels go through as they are`() {
        assertEquals(listOf(0f, 1f, 2f, 3f), (0..3).map { FitPro2Board.fanValue(it.toDouble()) })
    }

    @Test fun `AUTO and anything else is not sent`() {
        for (bad in listOf(4.0, -1.0, 1.5, 9.0)) assertNull(FitPro2Board.fanValue(bad))
    }

    @Test fun `a tap goes off, 1, 2, 3, off and never lands on AUTO`() {
        assertEquals(listOf(1, 2, 3, 0), (0..3).map { FitPro2Board.nextFan(it) })
        assertEquals(0, FitPro2Board.nextFan(4))
    }

    @Test fun `the board's report wins once our own write has landed`() {
        // The treadmill's fan key took it to 2 while the tile still said off.
        assertEquals(2, FitPro2Board.followFan(2, 0, settling = false))
        assertEquals(0, FitPro2Board.followFan(0, 3, settling = false))
        // And the next tap steps from there.
        assertEquals(3, FitPro2Board.nextFan(FitPro2Board.followFan(2, 0, settling = false)))
    }

    @Test fun `our own write owns the tile while it settles`() {
        assertEquals(2, FitPro2Board.followFan(0, 2, settling = true))
    }

    @Test fun `no report yet keeps the tile as it is`() {
        assertEquals(1, FitPro2Board.followFan(null, 1, settling = false))
    }

    @Test fun `a tile on AUTO shows what the fan is really doing`() {
        assertEquals(3, FitPro2Board.followFan(3, 4, settling = false))
    }

    @Test fun `a report outside the four levels is clamped`() {
        assertEquals(3, FitPro2Board.followFan(7, 0, settling = false))
        assertEquals(0, FitPro2Board.followFan(-1, 2, settling = false))
    }
}
