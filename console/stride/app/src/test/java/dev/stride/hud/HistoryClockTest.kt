package dev.stride.hud

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertSame
import org.junit.Test

class HistoryClockTest {
    private val now = 1_800_000_000_000L
    private val pending = History.Walk.from(JSONObject()
        .put("who", "Walker").put("distance", 350).put("elapsed", 100)
        .put("pendingBoot", 9).put("pendingStartMs", 30_000L))

    @Test fun `same boot recovers the start including pauses after a process restart`() {
        val reloaded = History.Walk.from(JSONObject(pending.json().toString()))
        val corrected = reloaded.dated(9, now, 700_000L)
        assertEquals(now - 670_000L, corrected.startedAt)
        assertEquals(350.0, corrected.distance, 0.0)
        assertFalse(corrected.json().has("pendingBoot"))
        assertFalse(corrected.json().has("pendingStartMs"))
        assertSame(corrected, corrected.dated(9, now + 5000, 708_000L))
    }

    @Test fun `another boot or missing boot counter leaves the walk undated`() {
        assertSame(pending, pending.dated(10, now, 900_000L))
        assertSame(pending, pending.dated(-1, now, 900_000L))
    }

    @Test fun `a reset clock or impossible uptime cannot supply a date`() {
        assertSame(pending, pending.dated(9, 1_262_304_000_000L, 60_000L))
        assertSame(pending, pending.dated(9, now, 20_000L))
    }

    @Test fun `legacy dates and unknown starts are preserved`() {
        for (date in listOf(0L, now)) {
            val legacy = History.Walk.from(JSONObject().put("startedAt", date))
            assertSame(legacy, legacy.dated(9, now, 900_000L))
            assertEquals(date, legacy.json().getLong("startedAt"))
        }
    }
}
