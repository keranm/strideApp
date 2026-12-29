package dev.stride.hud

import java.util.concurrent.atomic.AtomicReference

/**
 * A stop that has been asked for and not yet taken by the board.
 *
 * It has a place of its own, ahead of every other command. In the ordinary
 * queue the next press replaced it, so FAN or INCLINE straight after STOP left
 * the belt running until [MainActivity]'s enforceStopped noticed, seconds later.
 */
class StopOrder(private val tries: Int) {
    private val ref = AtomicReference<Map<FitPro.Field, Double>?>(null)
    @Volatile private var refusals = 0

    /** Each order is a new object, so an old answer cannot settle a newer stop. */
    fun give() {
        refusals = 0
        ref.set(HashMap(mapOf(FitPro.Field.WORKOUT_MODE to FitPro.Mode.PAUSE.toDouble())))
    }

    /**
     * What to send now, or null.
     *
     * @param moving a workout is running again, so the stop is over with.
     * @param paused the board already says it is paused, with no start on its way.
     */
    fun next(moving: Boolean, paused: Boolean): Map<FitPro.Field, Double>? {
        val now = ref.get() ?: return null
        if (!moving && !paused) return now
        ref.compareAndSet(now, null)
        return null
    }

    /** The board took [sent]. */
    fun landed(sent: Map<FitPro.Field, Double>?) {
        if (sent != null) ref.compareAndSet(sent, null)
    }

    /**
     * The board refused [sent]. One lost frame is worth repeating, but a board
     * that never accepts it must not hold up the deck and the fan for ever.
     * True when it has given up, which leaves it to enforceStopped.
     */
    fun refused(sent: Map<FitPro.Field, Double>?): Boolean {
        if (sent == null || ref.get() !== sent || ++refusals <= tries) return false
        return ref.compareAndSet(sent, null)
    }

    companion object {
        private val STARTS = setOf(FitPro.Mode.RUNNING, FitPro.Mode.WARM_UP, FitPro.Mode.RESUME)

        fun starts(w: Map<FitPro.Field, Double>?) = w?.get(FitPro.Field.WORKOUT_MODE)?.toInt() in STARTS

        /** [w] without anything that would drive the belt, for when no workout is running. */
        fun withoutBelt(w: Map<FitPro.Field, Double>): Map<FitPro.Field, Double>? =
            w.filter { (f, v) ->
                !(f == FitPro.Field.KPH && v > 0.0) && !(f == FitPro.Field.WORKOUT_MODE && v.toInt() in STARTS)
            }.ifEmpty { null }
    }
}
