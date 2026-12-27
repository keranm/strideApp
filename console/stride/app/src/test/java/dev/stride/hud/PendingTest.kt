package dev.stride.hud

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class PendingTest {
    private val kph = FitPro.Field.KPH
    private val grade = FitPro.Field.GRADE
    private val mode = FitPro.Field.WORKOUT_MODE
    private val p = Pending()

    @Test fun `a command that landed is cleared, or leaves the rest of itself`() {
        val a = mapOf(kph to 5.0)
        p.next = a; p.settle(a, null)
        assertNull(p.next)
        p.next = a; p.settle(a, mapOf(grade to 0.0))
        assertEquals(mapOf(grade to 0.0), p.next)
    }

    @Test fun `a press during the exchange is not lost`() {
        val a = mapOf(kph to 5.0)
        p.next = a; p.next = mapOf(kph to 5.1)
        p.settle(a, null)
        assertEquals(mapOf(kph to 5.1), p.next)
    }

    @Test fun `the same press twice is still two presses`() {
        val a = mapOf(kph to 5.0)
        p.next = a; p.next = mapOf(kph to 5.0)
        p.settle(a, null)
        assertEquals(mapOf(kph to 5.0), p.next)
    }

    @Test fun `a newer press joins what is left and wins over it`() {
        val a = mapOf(mode to 2.0, kph to 5.0, grade to 0.0)
        p.next = a; p.next = mapOf(kph to 6.0)
        p.settle(a, mapOf(kph to 5.0, grade to 0.0))
        assertEquals(mapOf(kph to 6.0, grade to 0.0), p.next)
    }

    @Test fun `a stop during the exchange is never undone`() {
        val a = mapOf(kph to 2.0, mode to 9.0)
        val running = mapOf(mode to FitPro.Mode.RUNNING.toDouble())
        val pause = mapOf(mode to FitPro.Mode.PAUSE.toDouble())
        p.next = a; p.next = pause; p.settle(a, running)
        assertEquals(pause, p.next)
        p.next = a; p.next = null; p.settle(a, running)
        assertNull("emptied by a wind-down", p.next)
    }

    @Test fun `numbers keep their point in every language`() {
        val was = java.util.Locale.getDefault()
        try {
            for (l in listOf("de-DE", "fr-FR", "ar-EG", "en-AU")) {
                java.util.Locale.setDefault(java.util.Locale.forLanguageTag(l))
                assertEquals("6.5", "%.1f".fmt(6.5)); assertEquals("12", "%d".fmt(12))
            }
        } finally { java.util.Locale.setDefault(was) }
    }
}
