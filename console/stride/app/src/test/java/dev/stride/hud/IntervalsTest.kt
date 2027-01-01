package dev.stride.hud

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class IntervalsTest {

    private fun make(id: String = "walk", top: Double = 12.0, edit: (Intervals.Setup) -> Intervals.Setup = { it }) =
        Intervals(edit(Intervals.byId(id)!!), 1.6, top, -3.0, 12.0)

    @Test fun `walks through every round and stops`() {
        val iv = make()
        assertEquals(1800.0, iv.totalSec, 0.0)
        val phases = ArrayList<Pair<Int, Boolean>>()
        while (!iv.done) {
            val now = iv.round to iv.working
            if (phases.lastOrNull() != now) phases += now
            iv.tick(0.2)
        }
        assertEquals((1..5).flatMap { listOf(it to true, it to false) }, phases)
        assertFalse("nothing after the last round is work", iv.working)
        assertEquals(iv.easyKph, iv.goalKph, 0.0)
        iv.tick(500.0)
        assertTrue(iv.done)
    }

    @Test fun `every change into work is counted down`() {
        for (p in Intervals.PROGRAMS) {
            val iv = make(p.id)
            iv.leadIn(5.0)
            var was = iv.working
            val seen = ArrayList<Int>()
            while (!iv.done) {
                if (iv.countdown > 0 && seen.lastOrNull() != iv.countdown) seen += iv.countdown
                iv.tick(0.2)
                if (iv.working != was) {
                    was = iv.working
                    assertEquals("${p.id} at ${iv.at}", listOf(5, 4, 3, 2, 1), seen)
                    seen.clear()
                }
            }
            assertTrue("no countdown to the cool-down", seen.isEmpty())
        }
    }

    @Test fun `the last recovery eases out over its final 30 seconds`() {
        for (p in Intervals.PROGRAMS.filter { it.easySec >= Intervals.EASE_MIN_SEC }) {
            val iv = make(p.id)
            iv.tick(iv.totalSec - 31.0)
            assertFalse(p.id, iv.easingOut)
            iv.tick(1.0)
            assertTrue(p.id, iv.easingOut)
            iv.tick(30.0)
            assertTrue(iv.done); assertFalse(iv.easingOut)
        }
        val early = make(); early.tick(340.0)
        assertFalse("only the last recovery", early.easingOut)
        val open = make("open"); open.tick(3600.0)
        assertFalse(open.easingOut)
    }

    @Test fun `a short last recovery is left for the full cool-down`() {
        val iv = make("ones")
        while (!iv.done) { assertFalse(iv.easingOut); iv.tick(0.2) }
    }

    @Test fun `the countdown says which way it is going`() {
        val iv = make()
        iv.tick(177.0)
        assertEquals(3, iv.countdown); assertFalse(iv.nextIsWork)
        iv.tick(180.0)
        assertEquals(3, iv.countdown); assertTrue(iv.nextIsWork)
    }

    @Test fun `coming back mid-work starts at recovery speed and loses no work`() {
        val iv = make()
        iv.tick(60.0)
        iv.leadIn(Intervals.LEAD_SEC)
        assertEquals(iv.easyKph, iv.goalKph, 0.0)
        assertTrue(iv.nextIsWork)
        iv.tick(19.0)
        assertFalse(iv.working); assertEquals(1, iv.countdown); assertEquals(60.0, iv.at, 0.0)
        iv.tick(2.0)
        assertTrue(iv.working); assertEquals(61.0, iv.at, 1e-9)
    }

    @Test fun `resume gives a full countdown at recovery speed`() {
        val iv = make()
        iv.tick(60.0)
        iv.leadIn(Intervals.RESUME_SEC)
        val counts = ArrayList<Int>()
        while (!iv.working) {
            assertEquals(iv.easyKph, iv.goalKph, 0.0)
            counts += iv.countdown
            iv.tick(1.0)
        }
        assertEquals(listOf(0, 0, 0, 0, 0, 5, 4, 3, 2, 1), counts)
    }

    @Test fun `coming back near the end of recovery still gives the full lead-in`() {
        val iv = make()
        iv.tick(357.0)
        iv.leadIn(20.0)
        var secs = 0
        while (!iv.working) {
            assertEquals("one countdown, at the end", if (secs >= 15) 20 - secs else 0, iv.countdown)
            iv.tick(1.0); secs++
        }
        assertEquals(20, secs)
        // Plenty of recovery left: carry on as it was.
        val other = make(); other.tick(200.0); other.leadIn(20.0)
        assertEquals(0.0, other.lead, 0.0)
    }

    @Test fun `never asks for more than the top speed`() {
        val iv = make("fours", top = 7.0) { it.with(15.0, 14.0, 0.0, 0, 0, 0) }
        assertEquals(7.0, iv.workKph, 0.0)
        assertTrue(iv.easyKph <= iv.workKph)
        iv.adoptKph(11.0)      // by hand, allowed now, but not remembered
        assertEquals(7.0, iv.workKph, 0.0)
        iv.tick(250.0)
        iv.adoptKph(11.0)
        assertEquals(7.0, iv.easyKph, 0.0)
    }

    @Test fun `a speed by hand holds for that phase in later rounds only`() {
        val iv = make()
        iv.adoptKph(6.8)
        assertEquals(6.8, iv.goalKph, 0.0)
        iv.tick(200.0)
        assertEquals("recovery is untouched", 4.0, iv.goalKph, 0.0)
        iv.tick(180.0)
        assertEquals("next round keeps it", 6.8, iv.goalKph, 0.0)
        iv.adoptKph(0.0)
        assertEquals("a stopped belt is not a speed", 6.8, iv.goalKph, 0.0)
    }

    @Test fun `hills move the deck and leave the speed alone`() {
        val iv = make("hills") { it.with(9.0, 9.0, 30.0, 0, 0, 0) }
        assertEquals(0.0, iv.goalKph, 0.0)
        assertEquals("inside the deck's range", 12.0, iv.goalGrade, 0.0)
        iv.adoptGrade(5.0)
        iv.tick(190.0)
        assertEquals(0.0, iv.goalGrade, 0.0)
        iv.tick(120.0)
        assertEquals(5.0, iv.goalGrade, 0.0)
    }

    @Test fun `only custom programs change shape, and only within limits`() {
        val fixed = Intervals.byId("walk")!!.with(7.0, 5.0, 0.0, 30, 30, 2)
        assertEquals(listOf(180, 180, 5), listOf(fixed.workSec, fixed.easySec, fixed.rounds))
        val c = Intervals.byId("custom")!!.with(7.0, 5.0, 0.0, 5, 9999, 99)
        assertEquals(listOf(30, 600, 20), listOf(c.workSec, c.easySec, c.rounds))
        val h = Intervals.byId("customhills")!!.with(0.0, 0.0, 4.0, 30, 30, 3)
        assertEquals("a hill needs time to arrive", listOf(120, 120, 3), listOf(h.workSec, h.easySec, h.rounds))
    }

    @Test fun `both changes the speed and the slope together`() {
        val iv = make("fasthills", top = 5.0)
        assertEquals("held to the top speed", 5.0, iv.goalKph, 0.0)
        assertEquals(3.0, iv.goalGrade, 0.0)
        iv.tick(180.0)
        assertEquals(4.0, iv.goalKph, 0.0)
        assertEquals(0.0, iv.goalGrade, 0.0)
        iv.leadIn(Intervals.LEAD_SEC)
        iv.tick(170.0)
        iv.leadIn(Intervals.LEAD_SEC)
        assertEquals("flat and slow until the lead-in is over", 4.0, iv.goalKph, 0.0)
        assertEquals(0.0, iv.goalGrade, 0.0)
    }

    @Test fun `both gives the deck time to climb`() {
        val s = Intervals.byId("customboth")!!.with(5.0, 4.0, 3.0, 30, 30, 4)
        assertEquals(Intervals.HILL_MIN_SEC, s.workSec)
        assertEquals(Intervals.HILL_MIN_SEC, s.easySec)
    }

    @Test fun `open waits to be asked, for ever`() {
        val iv = make("open")
        iv.tick(3600.0)
        assertFalse(iv.done); assertFalse(iv.working)
        assertEquals(0, iv.round); assertEquals(0, iv.countdown)
        assertEquals(iv.easyKph, iv.goalKph, 0.0)
        assertTrue(iv.drivesSpeed); assertFalse(iv.drivesGrade)
    }

    @Test fun `open counts down to work and not to recovery`() {
        val iv = make("open")
        assertTrue(iv.work())
        assertFalse("a second press adds nothing", iv.work())
        val seen = ArrayList<Int>()
        while (!iv.working) { if (seen.lastOrNull() != iv.countdown) seen += iv.countdown; iv.tick(0.2) }
        assertEquals(listOf(3, 2, 1), seen)
        assertEquals(1, iv.round); assertEquals(iv.workKph, iv.goalKph, 0.0)
        iv.tick(45.0)
        assertEquals(45.0, iv.phaseSec, 0.3)
        assertTrue(iv.recover())
        assertEquals("at once", iv.easyKph, iv.goalKph, 0.0)
        assertEquals(1, iv.round); assertEquals(0.0, iv.phaseSec, 0.0)
        iv.work(); iv.tick(3.0)
        assertEquals(2, iv.round); assertTrue(iv.working)
    }

    @Test fun `open recover calls off a countdown`() {
        val iv = make("open")
        iv.work(); iv.tick(2.0)
        assertTrue(iv.recover())
        iv.tick(10.0)
        assertFalse(iv.working); assertEquals(0, iv.round)
        assertFalse("nothing left to call off", iv.recover())
    }

    @Test fun `open comes back from a stop in recovery and stays there`() {
        for (presses in 0..1) {
            val iv = make("open")
            iv.work(); iv.tick(if (presses == 0) 1.0 else 30.0)
            iv.leadIn(Intervals.LEAD_SEC)
            iv.tick(600.0)
            assertFalse(iv.working); assertEquals(iv.easyKph, iv.goalKph, 0.0)
        }
    }

    @Test fun `open holds to the top speed and keeps a speed set by hand`() {
        val iv = make("open", top = 7.0) { it.with(15.0, 5.0, 0.0, 0, 0, 0) }
        iv.work(); iv.tick(3.0)
        assertEquals(7.0, iv.goalKph, 0.0)
        iv.adoptKph(6.5); iv.recover(); iv.work(); iv.tick(3.0)
        assertEquals(6.5, iv.goalKph, 0.0)
        assertEquals(5.0, iv.easyKph, 0.0)
    }

    @Test fun `the other kinds ignore the open buttons`() {
        val iv = make(); iv.tick(200.0)
        assertFalse(iv.work()); assertFalse(iv.recover())
        assertEquals(200.0, iv.at, 0.0); assertEquals(0.0, iv.lead, 0.0)
    }
}
