package dev.stride.hud

/**
 * Steers a [Intervals.HEART] workout by the runner's pulse.
 *
 * [Intervals] still owns the rounds, the countdown and the limits. This moves
 * the numbers inside them, the way a coach standing beside the belt would:
 *
 * * One small change, then wait and see. Nothing is added while the pulse is
 *   still climbing, because it runs behind the belt.
 * * Nothing is ever added in recovery, and recovery is not over until the pulse
 *   has come down, or a minute more has gone by.
 * * A speed set by hand is left alone for that round, and judged at its end.
 *   The one exception is [limitBpm], which eases off whoever set the speed.
 * * No pulse means no increases, and then recovery until it is back.
 *
 * Pure, so a whole workout can be run against a pretend heart in a test.
 */
class HeartPilot(private val iv: Intervals, hrMax: Int, private val stepKph: Double) {
    companion object {
        /** This close to a target is on it. */
        const val BAND = 5
        /** This far over is too far, and this close to recovery is recovered. */
        const val FAR = 10
        const val WAIT_SEC = 30.0
        /** The first minute of a round is the pulse catching up. */
        const val SETTLE_SEC = 45.0
        const val HOLD_SEC = 60.0
        const val LOST_SEC = 30.0
        /** Nobody's pulse does this between two readings. */
        const val JUMP = 20
        const val JUMP_SEC = 10.0
        private const val NOTE_SEC = 8.0
        private const val KEEP = 40

        /** Targets from a maximum, or 0 without one. */
        fun workFor(hrMax: Int): Int = Math.round(hrMax * 0.80).toInt()
        fun easyFor(hrMax: Int): Int = Math.round(hrMax * 0.65).toInt()
    }

    private val workBpm = iv.setup.workBpm
    private val easyBpm = iv.setup.easyBpm
    /** Typed targets outrank a maximum guessed from an age. */
    val limitBpm: Int = if (hrMax > 0) maxOf(hrMax, workBpm + FAR) else workBpm + FAR + BAND

    /** The pulse being acted on. 0 is no reading. */
    var bpm = 0; private set
    val goalBpm: Int get() = if (iv.working) workBpm else easyBpm
    /** A speed to offer, for one tap. 0 is nothing to offer. */
    var suggestKph = 0.0; private set
    var lost = false; private set
    /** Over the limit, and in recovery until it settles. */
    var backedOff = false; private set

    private var clock = 0.0
    private var lostFor = 0.0
    private var trusted = 0
    private var doubtFor = 0.0
    /** One reading a second, newest last. */
    private val recent = ArrayDeque<Int>()
    private var sampledAt = -1.0

    private var index = -1
    private var phaseSec = 0.0
    private var sinceMove = 0.0
    private var byHand = false
    private var beforeKph = 0.0
    private var beforeGrade = 0.0
    private var warned = false
    /** Recoveries in a row that ran out of time before the pulse came down. */
    private var slow = 0
    private var saidEnough = false

    private var passing = ""
    private var passingUntil = 0.0
    private val queue = ArrayDeque<Pair<Prompter.Line, Double>>()

    /** What to put on screen, as a key. Empty when there is nothing to add. */
    val note: String get() = when {
        lost -> "lost"
        backedOff -> "max"
        iv.holding -> "wait"
        suggestKph > 0.0 -> "try"
        clock < passingUntil -> passing
        else -> ""
    }

    private fun say(clip: String, note: String, after: Double = 0.0, urgent: Boolean = false) {
        queue += Prompter.Line(clip, urgent) to clock + after
        passing = note
        passingUntil = clock + after + NOTE_SEC
    }

    /** The next recorded line due, if any. Never on top of the countdown. */
    @Synchronized fun line(): Prompter.Line? {
        while (queue.isNotEmpty()) {
            val (line, due) = queue.first()
            if (clock < due) return null
            if (!line.urgent && clock - due > 6.0) { queue.removeFirst(); continue }
            if (iv.countdown in 1..3) return null
            queue.removeFirst()
            return line
        }
        return null
    }

    /** Listen without steering: the warm-up. */
    @Synchronized fun sense(dt: Double, raw: Int) {
        clock += dt
        if (raw <= 0) {
            lostFor += dt
            bpm = 0
            // After a real gap there is nothing to compare the next one with.
            if (lostFor >= JUMP_SEC) { trusted = 0; recent.clear() }
            return
        }
        lostFor = 0.0
        if (trusted == 0 || Math.abs(raw - trusted) <= JUMP) { trusted = raw; doubtFor = 0.0 }
        else {
            doubtFor += dt
            if (doubtFor >= JUMP_SEC) { trusted = raw; doubtFor = 0.0; recent.clear() }
        }
        bpm = trusted
        if (clock - sampledAt >= 1.0) {
            sampledAt = clock
            recent += bpm
            if (recent.size > KEEP) recent.removeFirst()
        }
    }

    /** How far the pulse has moved over the last [sec], or null if not known. */
    private fun moved(sec: Int): Int? =
        if (recent.size <= sec) null else recent.last() - recent[recent.size - 1 - sec]
    private val climbing: Boolean get() = (moved(20) ?: JUMP) >= 3
    private val falling: Boolean get() = (moved(15) ?: 0) <= -3
    private fun settled(): Double = recent.takeLast(15).let { if (it.isEmpty()) 0.0 else it.average() }

    /** Run the rounds for [dt] seconds, and steer. Instead of [Intervals.tick]. */
    @Synchronized fun tick(dt: Double, raw: Int) {
        sense(dt, raw)
        if (iv.done) return

        if (lostFor >= LOST_SEC) {
            if (!lost) { lost = true; suggestKph = 0.0; say("hr_lost", "lost", urgent = true) }
            iv.leadIn(Intervals.LEAD_SEC)
            // The rounds stand still, except for a recovery with time to run.
            if (iv.lead <= 0.0) iv.tick(dt, ready = false, maxHold = Double.MAX_VALUE)
            follow()
            return
        }
        if (lost) {
            if (bpm == 0) return
            lost = false
            recent.clear()
            say("hr_back", "back")
        }

        if (bpm >= limitBpm && !backedOff) {
            backedOff = true
            suggestKph = 0.0
            say("hr_max", "max", urgent = true)
            if (iv.working) { move(true, -2); iv.rest() }
            else {
                if (byHand) iv.set(false, minOf(iv.easyKph, beforeKph), minOf(iv.easyGrade, beforeGrade))
                byHand = false
                if (iv.lead > 0.0) iv.leadIn(Intervals.LEAD_SEC)
            }
        } else if (backedOff && bpm in 1..easyBpm + FAR) backedOff = false

        val ready = !backedOff && bpm in 1..easyBpm + FAR
        val held = iv.holding
        iv.tick(dt, ready, if (backedOff) Double.MAX_VALUE else HOLD_SEC)
        if (iv.holding && !held) say("hr_wait", "wait")
        if (held && !iv.holding) {
            if (ready) { slow = 0; say("hr_ready", "ready") }
            else {
                slow++
                move(true, -2)
                if (slow < 2) say("hr_easier", "easier")
            }
        }
        // Twice running, or two minutes after the limit, is the body saying
        // something. Theirs to decide.
        if (iv.holding && !saidEnough && (slow > 0 && iv.held >= HOLD_SEC - 12 || iv.held >= 2 * HOLD_SEC)) {
            saidEnough = true
            say("hr_enough", "enough")
        }
        follow()
        steer(dt)
    }

    /** Notice a new round, and judge the one before it. */
    private fun follow() {
        if (iv.index == index) return
        if (index >= 0) judge(index % 2 == 0)
        index = iv.index
        phaseSec = 0.0
        sinceMove = 0.0
        byHand = false
        warned = false
        suggestKph = 0.0
    }

    /** A speed or slope they chose: keep it for later rounds, or put it back. */
    private fun judge(work: Boolean) {
        if (!byHand || recent.isEmpty()) return
        val kph = if (work) iv.workKph else iv.easyKph
        val grade = if (work) iv.workGrade else iv.easyGrade
        if (kph <= beforeKph + 0.05 && grade <= beforeGrade + 0.05) return   // slower always stands
        if (settled() <= if (work) workBpm + BAND else easyBpm + FAR) {
            if (work) say("hr_keep", "keep", after = 3.0)
        } else iv.set(work, minOf(kph, beforeKph), minOf(grade, beforeGrade))
    }

    /** They have changed the speed or slope of this phase. Hands off until it ends. */
    @Synchronized fun hand(wasKph: Double, wasGrade: Double) {
        // A lead-in belongs to neither: this is only the speed to wait at.
        if (iv.lead > 0.0) return
        if (!byHand) { beforeKph = wasKph; beforeGrade = wasGrade }
        byHand = true
        suggestKph = 0.0
        sinceMove = 0.0
    }

    /** After a pause the old readings say nothing about now. */
    @Synchronized fun resumed() { recent.clear(); sinceMove = 0.0; suggestKph = 0.0 }

    private fun steer(dt: Double) {
        phaseSec += dt
        sinceMove += dt
        if (iv.lead > 0.0 || iv.countdown > 0 || bpm == 0 || doubtFor > 0.0) return
        if (!iv.working) {
            // Never pushed in recovery, only let down further if it has stalled.
            if (!byHand && phaseSec >= 60.0 && sinceMove >= WAIT_SEC && !falling &&
                bpm > easyBpm + BAND) move(false, -1)
            return
        }
        val over = bpm - workBpm
        if (byHand) {
            if (over <= BAND) suggestKph = 0.0
            else if (!warned && sinceMove >= WAIT_SEC) {
                warned = true
                if (iv.drivesSpeed) suggestKph =
                    (if (beforeKph < iv.workKph - 0.05) beforeKph else iv.workKph - 2 * stepKph)
                        .coerceAtLeast(iv.easyKph)
                say("hr_climb", "climb")
            }
            return
        }
        when {
            over > FAR && sinceMove >= WAIT_SEC / 2 && !falling -> move(true, -2)
            over > BAND && sinceMove >= WAIT_SEC && !falling -> move(true, -1)
            over < -BAND && sinceMove >= WAIT_SEC && phaseSec >= SETTLE_SEC &&
                !climbing && iv.left > WAIT_SEC -> move(true, 1)
        }
    }

    /**
     * [n] small steps, up or down. Speed goes on first and slope comes off
     * first, so the climb is only ever there on top of the speed.
     */
    private fun move(work: Boolean, n: Int) {
        var kph = if (work) iv.workKph else iv.easyKph
        var grade = if (work) iv.workGrade else iv.easyGrade
        repeat(Math.abs(n)) {
            if (n > 0) {
                if (iv.drivesSpeed && kph < iv.topKph - 0.01) kph += stepKph
                else if (iv.drivesGrade) grade += 1.0
            } else {
                val floor = if (work) iv.easyKph else iv.minKph
                if (iv.drivesGrade && grade > 0.01) grade = (grade - 1.0).coerceAtLeast(0.0)
                else if (iv.drivesSpeed) kph = (kph - stepKph).coerceAtLeast(floor)
            }
        }
        iv.set(work, kph, grade)
        sinceMove = 0.0
    }
}
