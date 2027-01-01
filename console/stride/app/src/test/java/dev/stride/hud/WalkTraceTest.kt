package dev.stride.hud

import org.junit.Assert.assertEquals
import org.junit.Test

class WalkTraceTest {
    private fun label(session: Int = Session.ACTIVE, segment: String = "", interval: String = "",
                      kind: String = "", drive: String = "", round: Int = 0) =
        WalkTrace.label(session, segment, interval, kind, drive, round)

    @Test fun `a workout without intervals keeps its own names`() {
        assertEquals("Walk", label())
        assertEquals("Steep bit", label(segment = "Steep bit"))
        assertEquals("Warm up", label(Session.WARMUP, interval = "ready", kind = Intervals.SPEED, round = 1))
        assertEquals("Cool down", label(Session.COOLDOWN, interval = "easy", kind = Intervals.SPEED, round = 6))
    }

    @Test fun `open intervals have no plan and are still named`() {
        assertEquals("Easy", label(interval = "easy", kind = Intervals.OPEN))
        assertEquals("Work", label(interval = "work", kind = Intervals.OPEN, round = 1))
        assertEquals("Recover", label(interval = "easy", kind = Intervals.OPEN, round = 1))
    }

    @Test fun `a lead-in after resume is recovery, whatever the plan says`() {
        assertEquals("Recover", label(segment = "Work", interval = "ready", kind = Intervals.SPEED, round = 2))
    }

    @Test fun `hills are climbs, by pulse or by clock`() {
        assertEquals("Climb", label(interval = "work", kind = Intervals.HILLS, round = 1))
        assertEquals("Climb", label(interval = "work", kind = Intervals.HEART, drive = Intervals.HILLS, round = 1))
        assertEquals("Work", label(interval = "work", kind = Intervals.HEART, drive = Intervals.SPEED, round = 1))
    }
}
