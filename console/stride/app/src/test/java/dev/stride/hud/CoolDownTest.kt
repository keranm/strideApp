package dev.stride.hud

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class CoolDownTest {

    /** Runs the glide the way the poll loop does, and returns the pace each second. */
    private fun run(start: Double, seconds: Int, floor: Double = 2.0,
                    at: (sec: Int, pace: Double, c: CoolDown, now: Long) -> Double? = { _, _, _, _ -> null }
    ): List<Double> {
        val c = CoolDown(start, floor, 0L, seconds * 1000L)
        var belt = start
        val out = ArrayList<Double>()
        for (tick in 0..seconds * 4) {
            val now = tick * 250L
            if (tick % 4 == 0) {
                at(tick / 4, belt, c, now)?.let { belt = it }
                out.add(belt)
            }
            val next = Math.round(c.step(belt, now) * 10) / 10.0
            if (next <= belt - 0.05) { belt = next; c.sent(next) }
        }
        return out
    }

    @Test fun `spreads the slow-down across every length on offer`() {
        for (min in Settings.COOLDOWN_CHOICES) for (start in listOf(5.0, 12.0, 19.0)) {
            val p = run(start, min * 60)
            assertTrue("never speeds up", p.zipWithNext().all { (a, b) -> b <= a })
            assertTrue("never drops suddenly", p.zipWithNext().all { (a, b) -> a - b <= 0.41 })
            val half = (min * 60 - 15) / 2
            assertEquals("halfway there at half time", (start + 2.0) / 2, p[half], 0.2)
            assertEquals("walking for the last stretch", 2.0, p[min * 60 - 12], 0.1)
        }
    }

    @Test fun `thirty seconds is enough to walk before the stop`() {
        for (start in listOf(4.0, 5.0, 10.5)) {
            val c = CoolDown(start, 2.0, 0L, 30_000L, CoolDown.SHORT_SETTLE_MS)
            var belt = start
            for (now in 0L..30_000L step 200L) {
                val next = Math.round(c.step(belt, now) * 10) / 10.0
                assertTrue("eases, never drops", belt - next <= 0.21)
                if (next <= belt - 0.05) { belt = next; c.sent(next) }
                if (now == 12_500L / 200 * 200) assertEquals((start + 2.0) / 2, belt, 0.3)
                if (now == 26_000L) assertEquals(2.0, belt, 0.1)
            }
        }
    }

    @Test fun `someone already slower than the floor is left alone`() {
        assertTrue(run(1.6, 120).all { it == 1.6 })
    }

    @Test fun `slowing by hand carries on from the new pace`() {
        val p = run(10.0, 120) { s, _, c, now -> if (s == 30) 5.0.also { c.adopt(it, now) } else null }
        assertTrue(p[31] <= 5.0)
        assertTrue(p[60] in 3.0..5.0)
        assertEquals(2.0, p[110], 0.1)
    }

    @Test fun `speeding up by hand is held, then eases off again`() {
        val p = run(8.0, 180) { s, _, c, now -> if (s == 60) 9.0.also { c.adopt(it, now) } else null }
        assertEquals(9.0, p[74], 0.01)
        assertTrue(p[90] < 9.0)
        assertEquals(2.0, p[170], 0.1)
    }

    @Test fun `the machine's own speed buttons count as by hand`() {
        val p = run(8.0, 180) { s, _, _, _ -> if (s == 60) 9.0 else null }
        assertEquals(9.0, p[74], 0.01)
        assertEquals(2.0, p[170], 0.1)
    }

    @Test fun `speeding up near the end still slows gradually`() {
        val p = run(8.0, 120) { s, _, c, now -> if (s == 100) 8.0.also { c.adopt(it, now) } else null }
        assertTrue(p.drop(101).zipWithNext().all { (a, b) -> a - b <= 1.1 })
    }

    @Test fun `a stalled loop does not catch up in one drop`() {
        val c = CoolDown(12.0, 2.0, 0L, 120_000L)
        assertTrue(12.0 - c.step(12.0, 60_000L) <= 1.0)
    }
}
