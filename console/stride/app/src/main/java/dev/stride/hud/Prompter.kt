package dev.stride.hud

/**
 * Chooses which recorded line to say, and when. It never touches the belt.
 *
 * The clips are fixed sentences in assets/voice, so they hold no names and no
 * numbers beyond the countdown. Anything with a figure in it stays on screen,
 * or is spoken by Home Assistant where somebody has set that up.
 *
 * Pure, so a whole workout can be run through it in a test. [ClipPlayer] makes
 * the noise.
 */
class Prompter {
    /** [urgent] lines cut off whatever is being said. The rest wait for quiet or are dropped. */
    data class Line(val clip: String, val urgent: Boolean = false)

    companion object {
        val START = listOf("start1", "start2")
        val WORK = listOf("work1", "work2")
        val EASY = listOf("easy1", "easy2", "easy3")
        val ANY = listOf("any1", "any2", "any3")
        val HILL = listOf("hill1", "hill2")

        /** Every clip the app can ask for. A missing one is silence, never an error. */
        val ALL = START + WORK + EASY + ANY + HILL + listOf(
            "three", "two", "one", "go", "climb", "recover", "work3",
            "rounds_half", "rounds_two", "rounds_last", "rounds_done",
            "warm_done", "half", "near", "hill_top", "hill_down", "hill_flat",
            "paused", "resumed", "key", "cooldown", "cooldown_half", "belt_stop",
            "done", "best", "km", "mile",
            // Heart rate intervals. HeartPilot says when.
            "hr_wait", "hr_ready", "hr_keep", "hr_climb", "hr_easier", "hr_enough", "hr_max", "hr_lost", "hr_back")

        const val ENCOURAGE_SEC = 360.0
        const val GROUND_GAP_SEC = 60.0
        /** Nothing else starts this close to a countdown. */
        const val CLEAR_SEC = 9.0
        private val RECORDS = listOf("Furthest", "Most climb", "Longest time", "Steepest", "Fastest")
    }

    private var last: Snapshot? = null
    private val turn = HashMap<List<String>, Int>()
    private var phase = -1
    private var phaseAt = 0.0
    private val said = HashSet<String>()
    private var spokeAt = 0.0
    private var groundAt = -GROUND_GAP_SEC

    private fun next(of: List<String>): String {
        val n = turn[of] ?: 0
        turn[of] = n + 1
        return of[n % of.size]
    }

    /** 3, 2, 1 and the word on the change. Null when [now] is not one of those. */
    fun countdown(was: Int, now: Int, working: Boolean, kind: String): String? = when {
        now == 3 -> "three"
        now == 2 -> "two"
        now == 1 -> "one"
        was == 1 && now == 0 -> if (!working) "recover" else if (kind == Intervals.HILLS) "climb" else "go"
        else -> null
    }

    /**
     * One frame. [remote] is true when Home Assistant is reading the coach's
     * own lines out, and then this keeps to what the coach does not say.
     */
    fun frame(s: Snapshot, remote: Boolean, sparing: Boolean): Line? {
        val was = last
        last = s
        if (was == null) return null
        val line = change(was, s, remote)
            ?: if (s.session != Session.ACTIVE || s.dmk) null
            else if (s.intervalKind == Intervals.OPEN) openRounds(s, sparing)
            else if (s.interval.isNotEmpty()) rounds(s, sparing)
            else if (remote) null
            else ground(was, s) ?: encourage(s, sparing)
        if (line != null) spokeAt = s.elapsed
        return line
    }

    private fun change(was: Snapshot, s: Snapshot, remote: Boolean): Line? {
        if (s.dmk && !was.dmk && s.session != Session.WELCOME && s.session != Session.SUMMARY)
            return Line("key", urgent = true)
        if (s.session == was.session) return null
        return when (s.session) {
            Session.WARMUP, Session.ACTIVE -> when (was.session) {
                Session.WELCOME -> {
                    turn.keys.retainAll(setOf(START))
                    phase = -1; spokeAt = 0.0; groundAt = -GROUND_GAP_SEC
                    if (remote) null else Line(next(START))
                }
                Session.PAUSED -> if (remote) null else Line("resumed", urgent = true)
                else -> null
            }
            Session.PAUSED -> if (s.dmk) null else Line("paused", urgent = true)
            Session.SUMMARY -> if (remote) null else
                Line(if (s.achievements.any { a -> RECORDS.any { a.startsWith(it) } }) "best" else "done", urgent = true)
            else -> null
        }
    }

    private fun rounds(s: Snapshot, sparing: Boolean): Line? {
        if (s.interval == "ready") return null
        val work = s.interval == "work"
        val key = s.round * 2 + if (work) 0 else 1
        if (key != phase) { phase = key; phaseAt = s.elapsed; said.clear() }
        val since = s.elapsed - phaseAt
        val left = s.segmentLeft
        val lastEasy = !work && s.round == s.rounds
        if (!lastEasy && left < CLEAR_SEC) return null
        fun once(id: String, clip: () -> String): Line? = if (said.add(id)) Line(clip()) else null

        if (work) {
            if (s.round == s.rounds && s.rounds > 1 && since >= 3.0) once("last") { "rounds_last" }?.let { return it }
            if (sparing || since + left < 59.0) return null
            // Every other round each, so no round gets both and none gets a speech.
            return if (s.round % 2 == 1) { if (since >= left) once("mid") { next(WORK) } else null }
            else if (left <= 18.0) once("near") { "work3" } else null
        }
        if (since < 4.0) return null
        return when {
            lastEasy -> once("easy") { "rounds_done" }
            s.rounds - s.round == 2 -> once("easy") { "rounds_two" }
            s.round * 2 == s.rounds && s.rounds > 2 -> once("easy") { "rounds_half" }
            sparing -> null
            else -> once("easy") { next(EASY) }
        }
    }

    /** Open intervals: nobody knows how long is left, so nothing here says. */
    private fun openRounds(s: Snapshot, sparing: Boolean): Line? {
        if (sparing || s.round == 0 || s.countdown > 0 || s.interval == "ready") return null
        val work = s.interval == "work"
        val key = s.round * 2 + if (work) 0 else 1
        if (key != phase) { phase = key; said.clear() }
        return if (work) { if (s.intervalSec >= 30.0 && said.add("mid")) Line(next(WORK)) else null }
        else if (s.intervalSec >= 4.0 && said.add("easy")) Line(next(EASY)) else null
    }

    /** Said as the ground changes, because these lines say "now". */
    private fun ground(was: Snapshot, s: Snapshot): Line? {
        if (s.segment == was.segment || s.segments == 0 || s.elapsed - groundAt < GROUND_GAP_SEC) return null
        val from = was.targetIncline
        val to = was.nextIncline
        val clip = when {
            to < -0.4 && from - to > 0.4 -> "hill_down"
            Math.abs(to) <= 0.4 && from >= 2.0 -> "hill_flat"
            else -> return null
        }
        groundAt = s.elapsed
        return Line(clip)
    }

    private fun encourage(s: Snapshot, sparing: Boolean): Line? =
        if (sparing || s.elapsed - spokeAt < ENCOURAGE_SEC) null else Line(next(ANY))

    /** The recorded stand-in for a line the coach has just put on screen, if there is one. */
    fun moment(kind: String, detail: String, s: Snapshot, miles: Boolean): Line? {
        // The countdown says all of this already.
        if (s.interval.isNotEmpty() && kind != "milestone") return null
        if (s.intervalKind == Intervals.OPEN) { if (s.countdown > 0) return null }
        else if (s.interval.isNotEmpty() && s.segmentLeft < CLEAR_SEC) return null
        val clip = when (kind) {
            "warmup_done" -> "warm_done"
            "halfway" -> "half"
            "final_stretch" -> "near"
            "hill_conquered" -> "hill_top"
            "cooldown" -> "cooldown"
            "cooldown_mid" -> "cooldown_half"
            "cooldown_end" -> "belt_stop"
            // The first mark is a half one, which "another kilometre" is not.
            "milestone" -> if ("split" !in detail) return null else if (miles) "mile" else "km"
            "segment" -> if (s.nextIncline >= 2.0 && s.nextIncline > s.targetIncline + 0.4) next(HILL) else return null
            else -> return null
        }
        spokeAt = s.elapsed
        return Line(clip, urgent = kind == "cooldown_end")
    }
}
