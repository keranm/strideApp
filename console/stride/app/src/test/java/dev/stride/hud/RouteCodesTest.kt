package dev.stride.hud

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test

class RouteCodesTest {
    private fun body(segs: String, name: String = "Beach") = """{"name":"$name","segments":$segs}"""

    @Test fun `codes are read however they are typed`() {
        for (t in listOf("K7Q-M2P", "k7qm2p", " k7q m2p ")) assertEquals("K7Q-M2P", RouteCodes.tidy(t))
        // O, 0 and 1 are never in a code, and neither is a path.
        for (t in listOf("", "K7Q", "K7Q-M2P4", "O7Q-M2P", "K0Q-M1P", "../../x")) assertNull(t, RouteCodes.tidy(t))
    }

    @Test fun `a good route is kept, with its own sums`() {
        val r = RouteCodes.parse("K7Q-M2P", body("[[0,500,1],[500,900,-3],[900,2000,12]]"))!!
        assertEquals("web-K7Q-M2P", r.getString("id"))
        assertEquals("Beach", r.getString("name"))
        assertEquals(2000.0, r.getDouble("distance_m"), 0.0)
        assertEquals(137, r.getInt("climb_m"))
        assertEquals(3, r.getJSONArray("segments").length())
    }

    @Test fun `ground that makes no sense is refused`() {
        for (s in listOf("[]", "[[0,300,1],[400,900,1]]", "[[0,300,1],[300,200,1]]", "[[0,300,90]]",
            "[[0,300,-20]]", "[[0,100,1]]", "[[0,900000,1]]", "[[50,900,1]]", "[[0,300]]", "[[0,300,\"x\"]]", "7"))
            assertNull(s, RouteCodes.parse("K7Q-M2P", body(s)))
        assertNull(RouteCodes.parse("K7Q-M2P", "<html>"))
    }

    @Test fun `a nameless route goes by its code, and a long name is cut`() {
        val s = "[[0,300,1]]"
        assertEquals("K7Q-M2P", RouteCodes.parse("K7Q-M2P", body(s, " "))!!.getString("name"))
        assertEquals(40, RouteCodes.parse("K7Q-M2P", body(s, "x".repeat(90)))!!.getString("name").length)
        assertNotNull(RouteCodes.parse("K7Q-M2P", body(s)))
    }
}
