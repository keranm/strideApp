package dev.stride.hud

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class PrompterTest {
    private fun snap(session: Int, elapsed: Double = 0.0, dmk: Boolean = false) = Snapshot(
        speed = 5.0, incline = 0.0, targetSpeed = 5.0, targetIncline = 0.0, distance = elapsed,
        elapsed = elapsed, calories = 0.0, pulse = 0, fan = 0, session = session, workout = "workout",
        dmk = dmk, ramping = "", phaseLeft = 0.0, boardMode = 2, avgSpeed = 5.0, maxSpeed = 5.0,
        avgIncline = 0.0, maxIncline = 0.0)

    /** A whole interval workout at 5 Hz: when each clip started, and what it was. */
    private fun play(id: String, sparing: Boolean = false, remote: Boolean = false): List<Pair<Double, String>> {
        val iv = Intervals(Intervals.byId(id)!!, 1.6, 12.0, -3.0, 12.0)
        val p = Prompter()
        val out = ArrayList<Pair<Double, String>>()
        p.frame(snap(Session.WELCOME), remote, sparing)
        var count = 0
        while (!iv.done) {
            val t = iv.at
            // Asked only when the number changes, as MainActivity.intervalBeep does.
            if (iv.countdown != count) p.countdown(count, iv.countdown, iv.working, iv.setup.kind)?.let { out += t to it }
            count = iv.countdown
            p.frame(snap(Session.ACTIVE, t).copy(interval = if (iv.working) "work" else "easy",
                intervalKind = iv.setup.kind, round = iv.round, rounds = iv.rounds,
                segmentLeft = iv.left), remote, sparing)?.let { out += t to it.clip }
            iv.tick(0.2)
        }
        return out
    }

    @Test fun `every clip is in the app for every voice`() {
        val dir = File("src/main/assets/voice")
        assertEquals(Settings.VOICES.sorted(), dir.list()!!.filter { !it.startsWith(".") }.sorted())
        for (v in Settings.VOICES)
            assertEquals(v, Prompter.ALL.map { "$it.mp3" }.sorted(), File(dir, v).list()!!.sorted())
    }

    @Test fun `every change gets its three two one`() {
        for (id in Intervals.PROGRAMS.map { it.id }) {
            val rounds = Intervals.byId(id)!!.rounds
            val said = play(id).map { it.second }
            val changes = rounds * 2 - 1
            for (n in listOf("three", "two", "one")) assertEquals("$id $n", changes, said.count { it == n })
            assertEquals(rounds, said.count { it == "recover" })
            val into = if (Intervals.byId(id)!!.kind == Intervals.HILLS) "climb" else "go"
            assertEquals(rounds - 1, said.count { it == into })
        }
    }

    @Test fun `nothing is still talking when a countdown starts`() {
        for (id in Intervals.PROGRAMS.map { it.id }) {
            val said = play(id)
            for ((a, b) in said.zipWithNext()) if (b.second == "three")
                assertTrue("$id: ${a.second} at ${a.first} runs into ${b.first}", b.first - a.first >= 4.0)
        }
    }

    @Test fun `the rounds are counted once each`() {
        val said = play("ones").map { it.second }
        for (c in listOf("rounds_half", "rounds_two", "rounds_last", "rounds_done"))
            assertEquals(c, 1, said.count { it == c })
        val quiet = play("ones", sparing = true).map { it.second }
        assertFalse(quiet.any { it in Prompter.WORK || it in Prompter.EASY || it == "work3" })
        assertTrue("rounds_last" in quiet)
    }

    @Test fun `stops and starts`() {
        val p = Prompter()
        fun f(s: Snapshot) = p.frame(s, remote = false, sparing = false)?.clip
        assertNull(f(snap(Session.WELCOME)))
        assertEquals("start1", f(snap(Session.WARMUP)))
        assertNull(f(snap(Session.ACTIVE, 60.0)))
        assertEquals("paused", f(snap(Session.PAUSED, 61.0)))
        assertEquals("resumed", f(snap(Session.ACTIVE, 61.0)))
        assertEquals("key", f(snap(Session.PAUSED, 62.0, dmk = true)))
        assertNull(f(snap(Session.PAUSED, 62.0)))
        assertEquals("best", f(snap(Session.SUMMARY, 62.0).copy(achievements = listOf("Fastest average pace"))))
        f(snap(Session.WELCOME))
        assertEquals("the other hello next time", "start2", f(snap(Session.WARMUP)))
        assertEquals("a busy week is not a record", "done",
            f(snap(Session.SUMMARY, 62.0).copy(achievements = listOf("6 workouts this week"))))
    }

    @Test fun `leaves the coach's lines to Home Assistant`() {
        val p = Prompter()
        p.frame(snap(Session.WELCOME), true, false)
        assertNull(p.frame(snap(Session.WARMUP), true, false))
        assertEquals("paused", p.frame(snap(Session.PAUSED), true, false)?.clip)
    }

    @Test fun `half a kilometre is not another kilometre`() {
        val p = Prompter()
        val s = snap(Session.ACTIVE, 300.0)
        assertNull(p.moment("milestone", "passed 500 m", s, false))
        assertEquals("km", p.moment("milestone", "passed 1 km (split 6:07/km)", s, false)?.clip)
        assertEquals("mile", p.moment("milestone", "passed 1 mi (split 9:07/mi)", s, true)?.clip)
    }

    @Test fun `open says one thing a round and never counts them`() {
        val p = Prompter()
        val iv = Intervals(Intervals.OPEN_PROGRAM, 1.6, 12.0, -3.0, 12.0)
        val said = ArrayList<String>()
        p.frame(snap(Session.WELCOME), false, false)
        var t = 0.0
        fun run(sec: Double) {
            val end = t + sec
            while (t < end) {
                p.frame(snap(Session.ACTIVE, t).copy(intervalKind = Intervals.OPEN, round = iv.round,
                    interval = if (iv.working) "work" else if (iv.lead > 0) "ready" else "easy",
                    countdown = iv.countdown, intervalSec = iv.phaseSec), false, false)?.let { said += it.clip }
                iv.tick(0.2); t += 0.2
            }
        }
        run(30.0)
        assertEquals("only the hello before the first round", listOf("start1"), said)
        said.clear()
        for (i in 1..3) { iv.work(); run(63.0); iv.recover(); run(60.0) }
        assertEquals(listOf("work1", "easy1", "work2", "easy2", "work1", "easy3"), said)
    }

    @Test fun `kilometres are still marked in open`() {
        val s = snap(Session.ACTIVE, 300.0).copy(intervalKind = Intervals.OPEN, interval = "work")
        assertEquals("km", Prompter().moment("milestone", "passed 1 km (split 6:07/km)", s, false)?.clip)
        assertNull(Prompter().moment("milestone", "passed 1 km (split 6:07/km)", s.copy(countdown = 2), false))
    }
}
