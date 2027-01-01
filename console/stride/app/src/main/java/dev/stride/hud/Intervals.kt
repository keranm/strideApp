package dev.stride.hud

import kotlin.math.ceil

/**
 * An interval workout: rounds of work and recovery, on a clock, or in [OPEN]
 * on the runner's own say-so.
 *
 * This is the one thing in STRIDE that changes the belt speed mid-workout
 * without a press, so the rules that keep that safe live here, where they can
 * be tested without a treadmill:
 *
 * * Work is never entered without a countdown. After a pause, the safety key or
 *   a skipped warm-up there is a lead-in at recovery speed first.
 * * [OPEN] never starts work by itself. [work] counts down first, [recover]
 *   does not wait, and after any stop it is back in recovery until asked.
 * * No speed it asks for is ever above [topKph], whatever was dialled in.
 * * A press on SPEED or INCLINE changes that phase for every round left. The
 *   clock never argues with the person on the belt.
 *
 * It only says what the belt and deck should be doing. `MainActivity` does the
 * moving, on the ramps and limits everything else uses.
 */
class Intervals(
    val setup: Setup,
    val minKph: Double,
    val topKph: Double,
    private val minGrade: Double,
    private val maxGrade: Double,
) {
    companion object {
        const val SPEED = "speed"
        const val HILLS = "hills"
        /** Faster and steeper together, then slower and flat. */
        const val BOTH = "both"
        /** No clock: they press WORK and RECOVER, for as many rounds as they like. */
        const val OPEN = "open"

        /** Speed, slope or both, steered by the pulse. See [HeartPilot]. */
        const val HEART = "heart"
        val BPM = 80..200

        /** Seconds between pressing WORK and the belt speeding up. */
        const val PRESS_SEC = 3.0

        /** Seconds of warning before the belt or deck changes. */
        const val COUNTDOWN_SEC = 5
        /** Recovery before work can start again after a stop. */
        const val LEAD_SEC = 20.0
        /** The same after RESUME. Twenty was dead time to stand through. */
        const val RESUME_SEC = 10.0

        /** The end of the last recovery, spent slowing to a walk and a stop. */
        const val EASE_SEC = 30.0
        /** A last recovery shorter than this is not a cool-down, and gets one after it. */
        const val EASE_MIN_SEC = 120

        val WORK_SEC = 30..600
        val EASY_SEC = 30..600
        /** The deck takes a while to climb, so a hill needs longer. */
        const val HILL_MIN_SEC = 120
        val ROUNDS = 1..20

        /**
         * The starting points. The speeds are gentle on purpose: they are only
         * what somebody sees before they have set their own.
         */
        val PROGRAMS = listOf(
            // Nemoto, Nose et al: five sets of 3 min brisk and 3 min easy.
            Setup("walk", "Interval walking", SPEED, 180, 180, 5, 6.0, 4.0),
            // Hood, Little, Gibala et al 2011, on bikes. Speeds are ours.
            Setup("ones", "One on, one off", SPEED, 60, 60, 10, 8.0, 5.0),
            Setup("fours", "Norwegian 4x4", SPEED, 240, 180, 4, 9.0, 5.0),
            Setup("custom", "Custom", SPEED, 120, 120, 6, 6.0, 4.0, custom = true),
            Setup("hills", "Hill repeats", HILLS, 180, 120, 5, workGrade = 6.0),
            Setup("customhills", "Custom hills", HILLS, 180, 180, 4, workGrade = 5.0, custom = true),
            // Speed and climb add up fast, so both start low.
            Setup("fasthills", "Fast hills", BOTH, 180, 180, 4, 5.5, 4.0, 3.0),
            Setup("customboth", "Custom fast hills", BOTH, 120, 120, 5, 5.5, 4.0, 3.0, custom = true),
        )

        /** On its own, because it has no rounds or times to list. */
        val OPEN_PROGRAM = Setup("open", "Open intervals", OPEN, 0, 0, 0, 6.0, 4.0)

        /** The targets are worked out from an age, or typed. 0 is neither yet. */
        val HEART_PROGRAM = Setup("heart", "Heart rate intervals", HEART, 180, 180, 5, 6.0, 4.0, 3.0,
            custom = true, drive = SPEED)

        val ALL: List<Setup> get() = PROGRAMS + OPEN_PROGRAM + HEART_PROGRAM

        fun byId(id: String): Setup? = ALL.firstOrNull { it.id == id }
    }

    /** One program with the numbers somebody chose for it. */
    data class Setup(
        val id: String,
        val name: String,
        val kind: String,
        val workSec: Int,
        val easySec: Int,
        val rounds: Int,
        val workKph: Double = 0.0,
        val easyKph: Double = 0.0,
        val workGrade: Double = 0.0,
        /** Times and rounds can be changed too, not just the effort. */
        val custom: Boolean = false,
        /** On [HEART], what the pulse moves: [SPEED], [HILLS] or [BOTH]. */
        val drive: String = "",
        val workBpm: Int = 0,
        val easyBpm: Int = 0,
    ) {
        private val moves: String get() = if (kind == HEART) drive else kind
        val drivesSpeed: Boolean get() = moves != HILLS
        val drivesGrade: Boolean get() = moves == HILLS || moves == BOTH

        /** Take somebody's own numbers, ignoring anything out of range. */
        fun with(work: Double, easy: Double, grade: Double, workS: Int, easyS: Int, n: Int,
                 how: String = "", workB: Int = 0, easyB: Int = 0): Setup {
            // A pulse needs time to arrive, as a hill does.
            val shortest = if (drivesGrade || kind == HEART) HILL_MIN_SEC else WORK_SEC.first
            return copy(
                workKph = if (work > 0.0) work else workKph,
                easyKph = if (easy > 0.0) easy else easyKph,
                workGrade = if (grade > 0.0) grade else workGrade,
                workSec = if (custom && workS > 0) workS.coerceIn(shortest, WORK_SEC.last) else workSec,
                easySec = if (custom && easyS > 0) easyS.coerceIn(shortest, EASY_SEC.last) else easySec,
                rounds = if (custom && n > 0) n.coerceIn(ROUNDS) else rounds,
            ).let { s ->
                if (kind != HEART) return s
                val hard = if (workB > 0) workB.coerceIn(BPM) else workBpm
                val soft = if (easyB > 0) easyB.coerceIn(BPM) else easyBpm
                val to = if (how in listOf(SPEED, HILLS, BOTH)) how else drive
                s.copy(drive = to,
                    // With both, slope is only ever added on top of the speed.
                    workGrade = if (to == HILLS) s.workGrade else 0.0,
                    workBpm = hard, easyBpm = if (hard > 0) minOf(soft, hard - HeartPilot.FAR) else soft)
            }
        }
    }

    val drivesSpeed = setup.drivesSpeed
    val drivesGrade = setup.drivesGrade
    val open = setup.kind == OPEN

    val rounds = setup.rounds
    private val roundSec = (setup.workSec + setup.easySec).toDouble()
    val totalSec = roundSec * rounds

    var workKph = safeKph(setup.workKph); private set
    var easyKph = minOf(safeKph(setup.easyKph), workKph); private set
    var workGrade = setup.workGrade.coerceIn(minGrade, maxGrade); private set
    var easyGrade = 0.0.coerceIn(minGrade, maxGrade); private set

    /** Seconds into the rounds. Stands still during a lead-in. */
    var at = 0.0; private set
    /** Seconds of lead-in still to go, at recovery speed. */
    var lead = 0.0; private set
    /** Seconds this recovery has been kept going past its time. */
    var held = 0.0; private set
    /** Waiting just short of the countdown for the pulse to come down. */
    var holding = false; private set
    private var maxHeld = 0.0

    /** [index] in an open workout. -1 until the first WORK. */
    private var pressed = -1
    /** Seconds since the last change, in an open workout. */
    var phaseSec = 0.0; private set

    /** An open workout is over when they say so. */
    val done: Boolean get() = !open && at >= totalSec
    /** 0-based: even is work, odd is recovery. */
    val index: Int
        get() = if (open) pressed
                else if (done) rounds * 2 - 1
                else (at / roundSec).toInt().coerceAtMost(rounds - 1).let { r ->
                    r * 2 + if (at - r * roundSec < setup.workSec) 0 else 1
                }
    /** 0 in an open workout that has not had its first WORK. */
    val round: Int get() = if (index < 0) 0 else index / 2 + 1
    private val slotIsWork: Boolean get() = !done && index % 2 == 0
    /** What the belt or deck should be doing now. A lead-in counts as recovery. */
    val working: Boolean get() = lead <= 0.0 && slotIsWork

    /** Seconds until something changes. */
    val left: Double
        get() = when {
            done -> 0.0
            open -> lead
            holding -> COUNTDOWN_SEC + (maxHeld - held).coerceIn(0.0, HeartPilot.HOLD_SEC)
            // Topping up a recovery: the change is at the end of both.
            lead > 0.0 && !slotIsWork -> lead + endOf(index) - at
            lead > 0.0 -> lead
            else -> endOf(index) - at
        }

    /** Whether the next change is into work. False for the end of the rounds. */
    val nextIsWork: Boolean
        get() = if (open) !slotIsWork
                else if (lead > 0.0 && slotIsWork) true
                else !done && index % 2 == 1 && index < rounds * 2 - 1
    private val lastSlot: Boolean get() = !open && index == rounds * 2 - 1

    /** The last recovery doubles as the cool-down, and it is time to slow for the stop. */
    val easingOut: Boolean
        get() = lastSlot && !done && setup.easySec >= EASE_MIN_SEC && left <= EASE_SEC

    /** 5, 4, 3, 2, 1 before a change, otherwise 0. */
    val countdown: Int
        get() = if (done || lastSlot || holding) 0
                else ceil(left).toInt().let { if (it in 1..COUNTDOWN_SEC) it else 0 }

    /** The speed to hold, or 0 when the speed is theirs. */
    val goalKph: Double
        get() = if (!drivesSpeed) 0.0 else if (working) workKph else easyKph
    val goalGrade: Double get() = if (working) workGrade else easyGrade

    fun startOf(i: Int): Double = i / 2 * roundSec + if (i % 2 == 0) 0 else setup.workSec
    fun endOf(i: Int): Double = i / 2 * roundSec + if (i % 2 == 0) setup.workSec.toDouble() else roundSec

    /**
     * [ready] false keeps a recovery going, for up to [maxHold] seconds, rather
     * than start counting down to work. It has no say once the count has begun.
     */
    @Synchronized fun tick(seconds: Double, ready: Boolean = true, maxHold: Double = 0.0) {
        var dt = seconds.coerceAtLeast(0.0)
        if (lead > 0.0) {
            val used = minOf(lead, dt)
            lead -= used
            dt -= used
            if (open) {
                phaseSec += used
                at += used
                if (lead <= 0.0) { pressed = (pressed + 1) / 2 * 2; phaseSec = 0.0 }
            }
        }
        if (open) { phaseSec += dt; at += dt; return }
        val was = index
        val gate = endOf(was) - COUNTDOWN_SEC
        if (!ready && !done && !slotIsWork && !lastSlot && held < maxHold && at <= gate && at + dt >= gate) {
            held += at + dt - gate
            maxHeld = maxHold
            at = gate
            holding = true
            return
        }
        holding = false
        at = (at + dt).coerceAtMost(totalSec)
        if (index != was) held = 0.0
    }

    /** Give up what is left of this work and recover. */
    @Synchronized fun rest() {
        if (open || !slotIsWork) return
        at = startOf(index + 1)
        lead = 0.0
        held = 0.0
    }

    /** New numbers for work or recovery, inside the same limits as any other. */
    @Synchronized fun set(work: Boolean, kph: Double, grade: Double) {
        if (drivesSpeed) { if (work) workKph = safeKph(kph) else easyKph = safeKph(kph) }
        if (drivesGrade) grade.coerceIn(minGrade, maxGrade).let { if (work) workGrade = it else easyGrade = it }
    }

    /** WORK. False if there is nothing to do: already working, or on the way. */
    @Synchronized fun work(): Boolean {
        if (!open || slotIsWork || lead > 0.0) return false
        lead = PRESS_SEC
        return true
    }

    /** RECOVER. Also takes back a WORK that is still counting down. */
    @Synchronized fun recover(): Boolean {
        if (!open) return false
        val waiting = lead > 0.0
        lead = 0.0
        if (!slotIsWork) return waiting
        pressed++
        phaseSec = 0.0
        return true
    }

    /** Hold the rounds at recovery for [seconds] before any work. */
    @Synchronized fun leadIn(seconds: Double) {
        if (open) { recover(); return }
        if (done) return
        // Already in recovery with long enough to go: nothing needs holding.
        if (!slotIsWork && endOf(index) - at >= seconds) { lead = 0.0; return }
        // In recovery with less than that left: top it up rather than adding on.
        lead = if (slotIsWork) seconds else seconds - (endOf(index) - at)
    }

    /** A speed chosen by hand. Holds for this phase in every round left. */
    @Synchronized fun adoptKph(kph: Double) {
        if (!drivesSpeed || kph < minKph) return
        if (working) workKph = safeKph(kph) else easyKph = safeKph(kph)
    }

    @Synchronized fun adoptGrade(grade: Double) {
        if (!drivesGrade) return
        val g = grade.coerceIn(minGrade, maxGrade)
        if (working) workGrade = g else easyGrade = g
    }

    private fun safeKph(kph: Double) = kph.coerceAtMost(topKph).coerceAtLeast(minKph)
}
