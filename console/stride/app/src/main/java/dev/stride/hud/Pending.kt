package dev.stride.hud

import java.util.concurrent.atomic.AtomicReference

/**
 * The next command for the board, which any thread may set.
 *
 * A frame takes long enough on the wire for somebody to press a button while it
 * is out. So whoever sent one says which command it was, and clears that one
 * only: a press that landed in the meantime is still waiting its turn.
 */
class Pending {
    private val ref = AtomicReference<Map<FitPro.Field, Double>?>(null)

    var next: Map<FitPro.Field, Double>?
        get() = ref.get()
        set(v) = ref.set(v)

    /**
     * [sent] is dealt with, and [then] is what is left of it to do.
     *
     * If something newer is waiting it wins wherever the two disagree, and a
     * newer change of mode replaces the rest outright. If the queue has been
     * emptied meanwhile, a stop did that, and [then] goes with it.
     */
    fun settle(sent: Map<FitPro.Field, Double>?, then: Map<FitPro.Field, Double>?) {
        while (true) {
            val now = ref.get()
            val put = when {
                now === sent -> then
                now == null || then == null || FitPro.Field.WORKOUT_MODE in now -> return
                else -> then + now
            }
            if (ref.compareAndSet(now, put)) return
        }
    }
}
