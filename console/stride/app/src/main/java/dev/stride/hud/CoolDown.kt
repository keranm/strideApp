package dev.stride.hud

/**
 * The pace of a cool-down: from whatever you were doing down to an easy walk,
 * spread across the whole time rather than dropped at the start.
 *
 * It re-plans from the current pace on every step, so there is no fixed line to
 * be dragged back to. Slow down by hand and it carries on from there; speed up
 * and it holds your pace for [HOLD_MS] before easing off again.
 *
 * It only ever takes speed off. [floorKph] is reached `settleMs` before the
 * end, so the last stretch is a steady walk and the stop is a small one.
 */
class CoolDown(startKph: Double, private val floorKph: Double, now: Long, leftMs: Long,
               settleMs: Long = SETTLE_MS) {

    companion object {
        const val SETTLE_MS = 15_000L
        /** The same at the end of a last recovery, where there are only 30 seconds. */
        const val SHORT_SETTLE_MS = 5_000L
        const val HOLD_MS = 15_000L
        /** A gap between steps longer than this is a stall, not time to catch up on. */
        const val MAX_STEP_MS = 1_000L
        /** Further from the last pace asked for than this, and somebody used the
         *  machine's own buttons. Less is the board rounding. */
        const val BY_HAND_KPH = 0.15
    }

    private val settleAt = now + leftMs - settleMs
    private var kph = startKph
    private var asked = startKph
    private var lastAt = now
    private var holdUntil = 0L

    /** A pace chosen by the person on the belt. It outranks the glide. */
    @Synchronized fun adopt(chosen: Double, now: Long) {
        if (chosen > asked) holdUntil = now + HOLD_MS
        kph = chosen
        asked = chosen
    }

    /** The pace to hold now, given what the belt is currently set to. */
    @Synchronized fun step(current: Double, now: Long): Double {
        val dt = (now - lastAt).coerceIn(0L, MAX_STEP_MS)
        lastAt = now
        if (Math.abs(current - asked) > BY_HAND_KPH) adopt(current, now)
        if (now < holdUntil || kph <= floorKph) return kph
        val left = settleAt - now
        // Out of time (held late, or a short cool-down): ease, never drop.
        val drop = if (left > dt) (kph - floorKph) * dt / left
                   else MainActivity.RAMP_KPH_PER_SEC * dt / 1000.0
        kph = (kph - minOf(drop, MainActivity.RAMP_KPH_PER_SEC * dt / 1000.0)).coerceAtLeast(floorKph)
        return kph
    }

    /** What was actually sent, after rounding to the display's grid. */
    @Synchronized fun sent(value: Double) { asked = value }
}
