package dev.stride.hud

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class HeartPilotTest {
    /** A pretend runner: the pulse heads for what the belt asks, 45 s behind. */
    private inner class Run(drive: String = "speed", val fitness: Double = 13.0, val lag: Double = 45.0,
                            top: Double = 12.0, hrMax: Int = 180, work: Int = 144, easy: Int = 117,
                            workKph: Double = 6.0, rounds: Int = 5) {
        val iv = Intervals(Intervals.HEART_PROGRAM.with(workKph, 4.0, 2.0, 180, 180, rounds, drive, work, easy),
            1.6, top, -3.0, 12.0)
        val pilot = HeartPilot(iv, hrMax, 0.3)
        val said = ArrayList<String>()
        val notes = ArrayList<String>()
        var t = 0.0
        var kph = 4.0
        var pulse = 90.0
        var read: (Double) -> Int = { it.toInt() }
        var fastest = 0.0
        var steepest = 0.0
        /** Extra beats that have nothing to do with the belt. */
        var extra = 0.0
        val counts = ArrayList<Int>()

        fun step() {
            val goal = if (iv.drivesSpeed) iv.goalKph else 5.0
            kph += (goal - kph).coerceIn(-0.2, 0.2)
            pulse += (55 + kph * fitness + iv.goalGrade * 5 + extra - pulse) * 0.2 / lag
            pilot.tick(0.2, read(pulse))
            pilot.line()?.let { said += it.clip }
            if (pilot.note.isNotEmpty() && notes.lastOrNull() != pilot.note) notes += pilot.note
            if (iv.countdown > 0 && counts.lastOrNull() != iv.countdown) counts += iv.countdown
            fastest = maxOf(fastest, iv.goalKph); steepest = maxOf(steepest, iv.goalGrade)
            t += 0.2
        }
        fun go(sec: Double) { val end = t + sec; while (t < end && !iv.done) step() }
        fun until(limit: Double = 9000.0, what: () -> Boolean) {
            val end = t + limit
            while (!what()) { step(); assertTrue("never happened", t < end) }
        }
    }

    @Test fun `brings the pulse to the target and keeps it there`() {
        for (drive in listOf("speed", "hills", "both")) {
            val r = Run(drive)
            r.until { r.iv.round == 5 && r.iv.working }
            r.go(150.0)
            assertTrue("$drive ended at ${r.pulse}", r.pulse in 132.0..152.0)
        }
    }

    @Test fun `never passes the top speed or the maximum`() {
        for (fitness in listOf(6.0, 9.0, 13.0, 17.0)) for (lag in listOf(25.0, 45.0, 80.0)) {
            val r = Run(fitness = fitness, lag = lag, top = 9.0)
            var peak = 0.0
            while (!r.iv.done) { r.step(); peak = maxOf(peak, r.pulse) }
            assertTrue(r.fastest <= 9.0)
            assertTrue("peak $peak for $fitness/$lag", peak < 165.0)
        }
    }

    @Test fun `both adds speed before slope and takes slope off first`() {
        val r = Run("both", fitness = 5.0, top = 7.0, work = 130, easy = 100)
        r.iv.set(true, 6.0, 0.0)
        r.until { r.iv.workGrade > 0.0 }
        assertEquals("only once at the top speed", 7.0, r.iv.workKph, 0.0)
        r.extra = 60.0
        val steep = r.iv.workGrade
        r.until { r.iv.workGrade < steep }
        assertEquals(7.0, r.iv.workKph, 0.0)
    }

    @Test fun `recovery waits for the pulse, but only a minute`() {
        val r = Run()
        r.until { r.iv.round == 1 && !r.iv.working }
        r.extra = 60.0     // tired: it will not come down
        val began = r.t
        r.until { r.iv.holding }
        assertEquals("no countdown while it waits", 0, r.iv.countdown)
        r.until { r.iv.working }
        assertEquals(240.0, r.t - began, 1.5)
        assertTrue("hr_wait" in r.said && "hr_easier" in r.said)
        assertEquals(listOf(5, 4, 3, 2, 1), r.counts.takeLast(5))
    }

    @Test fun `recovery is never cut short, and ends as soon as the pulse is down`() {
        val r = Run()
        r.until { r.iv.round == 1 && !r.iv.working }
        val began = r.t
        r.extra = 60.0
        r.until { r.iv.holding }
        r.go(10.0)
        r.read = { 110 }; r.pilot.resumed()
        r.until { r.iv.working }
        val took = r.t - began
        assertTrue("$took", took in 190.0..215.0)
        assertTrue("hr_ready" in r.said)
        val easy = Run()
        easy.until { easy.iv.round == 1 && !easy.iv.working }
        val from = easy.t; easy.until { easy.iv.working }
        assertEquals(180.0, easy.t - from, 1.0)
        assertFalse("hr_wait" in easy.said)
    }

    @Test fun `two slow recoveries running suggest stopping`() {
        val r = Run()
        r.until { r.iv.round == 1 && !r.iv.working }
        r.read = { 140 }     // not too high, but not coming down either
        r.until { r.iv.round == 3 && r.iv.working }
        assertEquals(1, r.said.count { it == "hr_enough" })
        assertEquals("said once, not both times", 1, r.said.count { it == "hr_easier" })
        assertFalse("still theirs to end", r.iv.done)
    }

    @Test fun `a pulse that stays high after the maximum suggests stopping`() {
        val r = Run()
        r.go(100.0)
        r.read = { 185 }
        r.go(600.0)
        assertFalse(r.iv.working)
        assertEquals(1, r.said.count { it == "hr_enough" })
    }

    @Test fun `their speed is left alone, then kept if the heart is happy`() {
        val r = Run(fitness = 10.0)
        r.go(30.0)
        r.pilot.hand(r.iv.goalKph, 0.0); r.iv.adoptKph(8.4)
        while (r.iv.working) { assertEquals(8.4, r.iv.goalKph, 1e-9); r.step() }
        assertEquals(8.4, r.iv.workKph, 1e-9)
        r.go(6.0)
        assertTrue("hr_keep" in r.said)
    }

    @Test fun `their speed is questioned, not changed, and undone for later rounds`() {
        val r = Run(fitness = 13.0)
        r.go(20.0)
        val was = r.iv.goalKph
        r.pilot.hand(was, 0.0); r.iv.adoptKph(8.0)
        while (r.iv.working) { assertEquals(8.0, r.iv.goalKph, 1e-9); r.step()
            if ("hr_climb" in r.said && r.iv.working) assertEquals(was, r.pilot.suggestKph, 1e-9) }
        assertTrue("hr_climb" in r.said)
        assertEquals("back to what worked", was, r.iv.workKph, 1e-9)
        assertEquals(0.0, r.pilot.suggestKph, 0.0)
    }

    @Test fun `slowing down is always kept`() {
        val r = Run()
        r.go(20.0)
        r.pilot.hand(6.0, 0.0); r.iv.adoptKph(5.0)
        while (r.iv.working) { assertEquals(5.0, r.iv.goalKph, 1e-9); r.step() }
        assertEquals(5.0, r.iv.workKph, 1e-9)
    }

    @Test fun `the maximum outranks everybody`() {
        val r = Run()
        r.go(20.0)
        r.pilot.hand(6.0, 0.0); r.iv.adoptKph(11.0)
        r.until { r.pilot.backedOff }
        assertFalse(r.iv.working)
        assertEquals(r.iv.easyKph, r.iv.goalKph, 0.0)
        assertTrue("hr_max" in r.said)
        r.until { r.iv.working }
        assertTrue("came down first", r.pulse <= 128.0)
        assertTrue(r.iv.workKph <= 6.0)
    }

    @Test fun `a lost signal eases off and counts back in`() {
        val r = Run()
        r.go(60.0)
        r.read = { 0 }
        val speed = r.iv.goalKph
        r.go(28.0)
        assertTrue("nothing added", r.iv.goalKph <= speed); assertTrue(r.iv.working)
        r.go(4.0)
        assertFalse(r.iv.working); assertEquals("lost", r.pilot.note)
        val at = r.iv.at
        r.go(600.0)
        assertEquals("the rounds wait", at, r.iv.at, 0.3); assertFalse(r.iv.working)
        r.read = { it.toInt() }
        r.counts.clear()
        r.until { r.iv.working }
        assertEquals(listOf(5, 4, 3, 2, 1), r.counts)
        assertEquals(listOf("hr_lost", "hr_back"), r.said.filter { it == "hr_lost" || it == "hr_back" })
    }

    /** A strap coming back read 47 on 2026-12-28, and the belt sped up on it. */
    @Test fun `the first readings after a gap never add speed`() {
        val r = Run()
        r.go(60.0)
        r.read = { 0 }
        r.go(16.0)
        val speed = r.iv.goalKph
        r.read = { 47 }
        r.go(3.0)
        r.read = { it.toInt() }
        r.go(18.0)
        assertTrue(r.iv.working)
        assertEquals(speed, r.iv.goalKph, 0.001)
    }

    @Test fun `no signal in recovery never runs on into work`() {
        val r = Run()
        r.until { r.iv.round == 1 && !r.iv.working }
        r.read = { 0 }
        r.go(1200.0)
        assertFalse(r.iv.working); assertEquals(1, r.iv.round)
    }

    @Test fun `a misread jump is not acted on`() {
        val r = Run()
        r.go(100.0)
        r.read = { 200 }
        r.go(8.0)
        assertFalse(r.pilot.backedOff)
        r.read = { it.toInt() }
        r.go(5.0)
        assertFalse("hr_max" in r.said)
        r.read = { 200 }
        r.go(12.0)
        assertTrue("but one that stays is believed", r.pilot.backedOff)
    }

    @Test fun `nothing is added in recovery`() {
        val r = Run()
        r.until { r.iv.round == 1 && !r.iv.working }
        r.read = { 85 }; r.pilot.resumed()
        val easy = r.iv.easyKph
        while (!r.iv.working) { assertTrue(r.iv.goalKph <= easy); r.step() }
    }

    @Test fun `a fast recovery set by hand is undone at the maximum`() {
        val r = Run()
        r.until { r.iv.round == 1 && !r.iv.working }
        r.pilot.hand(r.iv.goalKph, 0.0); r.iv.adoptKph(11.0)
        r.read = { 185 }; r.pilot.resumed()
        r.go(12.0)
        assertTrue(r.pilot.backedOff)
        assertTrue("${r.iv.goalKph}", r.iv.goalKph <= 4.0)
        assertFalse(r.iv.working)
    }

    @Test fun `a speed set while waiting to start is not taken for a work speed`() {
        val r = Run()
        r.iv.leadIn(20.0)
        r.pilot.hand(r.iv.goalKph, 0.0); r.iv.adoptKph(4.5)
        r.until { r.iv.round == 1 && !r.iv.working }
        assertTrue("work was still steered from 6", r.iv.workKph >= 5.4)
    }

    @Test fun `both starts flat and a favourite keeps every number`() {
        val s = Intervals.HEART_PROGRAM.with(7.0, 4.5, 5.0, 240, 150, 4, "both", 150, 120)
        assertEquals(0.0, s.workGrade, 0.0)
        assertEquals(5.0, Intervals.HEART_PROGRAM.with(7.0, 4.5, 5.0, 0, 0, 0, "hills", 150, 120).workGrade, 0.0)
        val o = Favourite.read(Favourite.intervals(s))!!
        assertEquals(listOf("both", 150, 120, 4), listOf(o.getString("drive"), o.getInt("workBpm"), o.getInt("easyBpm"), o.getInt("rounds")))
    }

    @Test fun `targets come from an age or are typed`() {
        assertEquals(144, HeartPilot.workFor(180)); assertEquals(117, HeartPilot.easyFor(180))
        val s = Intervals.HEART_PROGRAM.with(0.0, 0.0, 0.0, 30, 9999, 3, "both", 150, 149)
        assertEquals(listOf(120, 600, 3, 150, 140), listOf(s.workSec, s.easySec, s.rounds, s.workBpm, s.easyBpm))
        assertTrue(s.drivesSpeed && s.drivesGrade)
        assertEquals("nonsense is ignored", "speed", Intervals.HEART_PROGRAM.with(0.0, 0.0, 0.0, 0, 0, 0, "fly").drive)
    }
}
