package dev.stride.hud

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Test

class FavouriteTest {
    private fun program(id: String) = Intervals.byId(id)!!

    @Test fun `the same workout is the same favourite`() {
        assertEquals(Favourite.guided("rolling", 30), Favourite.guided("rolling", 30))
        assertNotEquals(Favourite.guided("rolling", 30), Favourite.guided("rolling", 20))
        assertNotEquals(Favourite.route("a", true), Favourite.route("a", false))
        val s = program("fours")
        assertEquals(Favourite.intervals(s), Favourite.intervals(s.copy(workKph = 9.0004)))
        assertNotEquals(Favourite.intervals(s), Favourite.intervals(s.copy(workKph = 9.1)))
    }

    @Test fun `every interval program comes back as it was saved`() {
        for (p in Intervals.PROGRAMS) {
            val mine = p.with(7.3, 4.2, 4.5, 150, 135, 7)
            val o = Favourite.read(Favourite.intervals(mine))!!
            val back = program(o.getString("id")).with(o.optDouble("workKph", 0.0), o.optDouble("easyKph", 0.0),
                o.optDouble("workGrade", 0.0), o.optInt("workSec"), o.optInt("easySec"), o.optInt("rounds"))
            assertEquals(p.id, Favourite.intervals(mine), Favourite.intervals(back))
            assertEquals(mine.workSec, back.workSec)
            assertEquals(mine.rounds, back.rounds)
        }
    }

    @Test fun `hills do not remember a speed`() {
        assertFalse(Favourite.read(Favourite.intervals(program("hills")))!!.has("workKph"))
    }

    @Test fun `rubbish is no favourite`() {
        assertNull(Favourite.read(""))
        assertNull(Favourite.read("{nope"))
    }
}
