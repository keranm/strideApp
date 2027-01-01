package dev.stride.hud

import android.os.SystemClock
import org.json.JSONArray
import org.json.JSONObject
import kotlin.math.abs
import kotlin.math.roundToInt
import kotlin.math.roundToLong

/**
 * Local-first in-workout coaching engine.
 *
 * Runs entirely on the console at 5 Hz with zero network or LLM dependency.
 * Every coaching moment produces a ready-to-display line immediately (0 ms
 * latency). Home Assistant is strictly optional: if connected and enabled, the
 * console publishes the moment — including its own [Moment.line] — so HA can
 * synthesise voice audio (TTS) or optionally override the wording.
 *
 * Design principles:
 * * **Silence is the default.** Holding a steady pace for 20 minutes is not an
 *   event. Speak only on meaningful terrain changes, earned hill conquests,
 *   real split / ghost comparisons, physiological shifts (cardiac drift, fast
 *   HR recovery, sustained redline), or key workout landmarks.
 * * **Phase- and intensity-aware.** Never nag about pace drops in warm-up,
 *   cool-down, or on steep climbs. Adapt HR thresholds to running vs walking.
 * * **History-aware.** Uses [Baseline] from on-device `history.json` so the
 *   coach knows what you ran last time on this plan and whether you're ahead.
 * * **Unit- and preference-aware.** Honours km/mi, `coach_on`, `coach_talk`,
 *   `coach_voice`, and `coach_milestones`.
 * * **Nothing here touches the belt.** Speed is only ever suggested.
 */
class Coach(private val clock: () -> Long = { SystemClock.elapsedRealtime() }) {

    companion object {
        // --- Voices (matching Settings.COACH_VOICE) ---
        const val VOICE_SUPPORTIVE = "Supportive Friend"
        const val VOICE_DRILL = "Drill Sergeant"
        const val VOICE_DATA = "Data Nerd"
        const val VOICE_ZEN = "Zen Master"

        // --- Talk levels (matching Settings.COACH_TALK) ---
        const val TALK_SPARING = "sparing"
        const val TALK_NORMAL = "normal"
        const val TALK_CHATTY = "chatty"

        // --- Base timing & rate limits ---
        const val MIN_GAP_MS = 90_000L
        /** Form cues from the phone: one every three minutes at most. */
        const val FORM_GAP_MS = 3 * 60_000L
        const val SEGMENT_GAP_MS = 15_000L
        const val LOOKAHEAD_S = 15.0
        const val LOOKAHEAD_M = 25.0
        const val SEGMENT_MIN_CHANGE_ROUTE = 2.0
        const val SEGMENT_MIN_CHANGE_PLAN = 1.0
        const val SUMMARY_MIN_MS = 4 * 60_000L + 30_000L
        const val SUMMARY_AT = 0.98
        /** Left in a cool-down when its closing line is written, and when it
         *  warns that the belt is about to stop. */
        const val COOL_SUMMARY_S = 30.0
        const val COOL_END_S = 10.0
        const val COOL_HR_DROP_BPM = 8

        // --- Pace / effort thresholds ---
        const val RUN_SPEED_KPH = 7.2
        const val STEEP_GRADE = 4.0
        const val HILL_CONQUER_GRADE = 4.5
        const val HILL_CONQUER_MIN_MS = 45_000L
        const val HILL_CONQUER_DELAY_MS = 20_000L
        const val HILL_CONQUER_EXPIRE_MS = 55_000L

        // --- HR recovery (1-min drop after a climb) ---
        const val RECOVERY_MIN_PEAK_BPM = 130
        const val RECOVERY_MIN_DROP_BPM = 12
        const val RECOVERY_WINDOW_MIN_MS = 55_000L
        const val RECOVERY_WINDOW_MAX_MS = 95_000L

        // --- Cardiac drift (same speed & grade, rising HR over 12-16 min) ---
        const val DRIFT_LOOKBACK_MIN = 12
        const val DRIFT_MIN_BPM = 10
        const val DRIFT_MAX_BPM = 35
        const val DRIFT_SPEED_TOL_KPH = 0.35
        const val DRIFT_GRADE_TOL = 0.6
        const val DRIFT_GAP_MS = 15 * 60_000L

        // --- Heart-rate zones (intensity-adapted) ---
        const val Z1_TOP = 0.60
        const val Z2_TOP = 0.70
        const val Z3_TOP = 0.80
        const val Z4_TOP = 0.90
        const val WALK_ZONE_FLOOR = 0.58
        const val WALK_ZONE_CEIL = 0.85
        const val RUN_ZONE_CEIL = 0.93
        const val ZONE_HOLD_WALK_MS = 75_000L
        const val ZONE_HOLD_RUN_MS = 90_000L
        const val ZONE_LOW_HOLD_MS = 90_000L
        const val ZONE_GAP_MS = 10 * 60_000L
        const val ZONE_MAX_PER_RUN = 2
        const val HR_SETTLED_AFTER_S = 240.0
        const val ZONE_NUDGE_KPH = 0.5

        // --- Pace drop (only on flat/gentle ground, never during cooldown) ---
        const val DROP_HOLD_MS = 60_000L
        const val DROP_RATIO = 0.82
        const val DROP_GAP_MS = 8 * 60_000L

        // --- Units ---
        const val M_PER_KM = 1000.0
        const val M_PER_MILE = 1609.344
        const val KPH_TO_MPH = 0.621371

        val ZONE_WORDS = arrayOf(
            "", "barely ticking over", "easy aerobic", "steady",
            "working hard", "flat out",
        )
    }

    /** Runtime preferences read from [Settings]. */
    data class Config(
        val enabled: Boolean = true,
        val talk: String = TALK_NORMAL,
        val voice: String = VOICE_SUPPORTIVE,
        val milestones: Boolean = true,
        val imperial: Boolean = false,
        /**
         * Seconds of lookahead lead time to add when Home Assistant TTS is
         * active (e.g. 3 s for Piper), so a terrain cue fires early, arrives
         * with audio ~2-3 s later, and still states the exact remaining time.
         */
        val voiceLeadSec: Double = 0.0,
    )

    /** Prior workout context from on-device [History], scoped to the current walker & plan. */
    data class Baseline(
        val samePlanLast: History.Walk? = null,
        val samePlanBestDistance: Double = 0.0,
        val recentAvgSpeed: Double = 0.0,
        val recentAvgPulse: Int = 0,
        val runsThisWeek: Int = 0,
        val totalRuns: Int = 0,
    ) {
        companion object {
            fun from(
                walks: List<History.Walk>,
                plan: String,
                planTotalSec: Double,
                nowEpochMs: Long,
            ): Baseline {
                if (walks.isEmpty()) return Baseline()
                val samePlan = if (plan.isNotBlank()) {
                    walks.filter { w ->
                        w.plan.equals(plan, ignoreCase = true) &&
                            (planTotalSec <= 0.0 ||
                                (w.elapsed >= planTotalSec * 0.80 && w.elapsed <= planTotalSec * 1.25))
                    }
                } else emptyList()

                val recent = walks.take(8)
                val avgSpd = recent.map { it.avgSpeed }.filter { it > 0.5 }
                    .let { if (it.isEmpty()) 0.0 else it.average() }
                val avgHr = recent.map { it.avgPulse }.filter { it > 0 }
                    .let { if (it.isEmpty()) 0 else it.average().roundToInt() }
                val week = if (nowEpochMs > 0L) {
                    walks.count { it.startedAt >= nowEpochMs - History.WEEK_MS }
                } else 0

                return Baseline(
                    samePlanLast = samePlan.firstOrNull(),
                    samePlanBestDistance = samePlan.maxOfOrNull { it.distance } ?: 0.0,
                    recentAvgSpeed = avgSpd,
                    recentAvgPulse = avgHr,
                    runsThisWeek = week,
                    totalRuns = walks.size,
                )
            }
        }
    }

    /**
     * A coaching moment decided by the console.
     *
     * [line] is always populated and ready to show immediately at 0 ms.
     * [detail] describes the underlying signal for logging or optional HA/LLM hooks.
     */
    data class Moment(
        val kind: String,
        val line: String,
        val detail: String,
        val priority: Int = 1,
    )

    private data class MinuteSample(
        val minute: Int,
        val speed: Double,
        val incline: Double,
        val pulse: Int,
    )

    // --- Configuration & baseline (updated by caller) ---
    @Volatile var config: Config = Config()
    @Volatile var baseline: Baseline = Baseline()

    // --- Session state (poll-thread owned) ---
    private var lastSession = Session.WELCOME
    private var lastSpokeAt = 0L
    private var lastSegmentSpokeAt = 0L
    private var pausedAt = 0L
    private val kindLastAt = HashMap<String, Long>()
    private val kindCount = HashMap<String, Int>()
    private val usedVariants = HashSet<String>()

    private var openingSent = false
    private var openingSentAt = 0L
    private var halfwaySent = false
    private var finalStretchSent = false
    private var summarySent = false

    // The cool-down's own three lines: starting, midway, about to stop.
    private var coolStartSent = false
    private var coolMidSent = false
    private var coolEndSent = false
    private var coolPeakHr = 0

    // Segment lookahead tracking
    private var lastSegment = 0
    private var warnedFor = 0
    private var spokenIncline = 0.0

    // Milestone & split tracking
    private var nextMarkM = M_PER_KM
    private var halfMarkDone = false
    private var lastSplitElapsed = 0.0
    private var lastSplitDistance = 0.0
    private val splitPacesSec = ArrayList<Double>() // seconds per full unit (km or mi)

    // Climb conquest & post-climb HR recovery tracking
    private var inClimb = false
    private var climbStartAt = 0L
    private var climbPeakGrade = 0.0
    private var climbPreSpeed = 0.0
    private var climbMinSpeed = Double.MAX_VALUE
    private var climbPeakHr = 0
    private var pendingConquestAt = 0L
    private var pendingConquestGrade = 0.0
    private var pendingConquestHeld = false
    private var pendingConquestSpeed = 0.0
    private var pendingConquestLastBig = false
    private var recoveryArmedAt = 0L
    private var recoveryPeakHr = 0
    private var recoveryFiredForClimb = false

    // Cardiac drift tracking (1-minute rolling buckets)
    private var bucketMinute = -1
    private var bucketSamples = 0
    private var bucketSpeedSum = 0.0
    private var bucketGradeSum = 0.0
    private var bucketHrSum = 0
    private var bucketHrCount = 0
    private val minuteHistory = ArrayDeque<MinuteSample>()
    private var lastDriftHr = 0

    // Zone & pace-drop timers
    private var dropSince = 0L
    private var cruiseSpeed = 0.0
    private var zoneLowSince = 0L
    private var zoneHighSince = 0L
    private var lastZoneHighHr = 0

    // In-flight HA tracking (optional voice / override)
    @Volatile private var awaitingSince = 0L
    @Volatile private var awaitingKind = ""
    private val said = ArrayDeque<String>()

    /** Reset all per-workout state. */
    fun reset() {
        lastSpokeAt = 0L
        lastSegmentSpokeAt = 0L
        pausedAt = 0L
        kindLastAt.clear()
        kindCount.clear()
        usedVariants.clear()

        openingSent = false
        openingSentAt = 0L
        halfwaySent = false
        finalStretchSent = false
        summarySent = false
        resetCoolDown()

        lastSegment = 0
        warnedFor = 0
        spokenIncline = 0.0

        val unitM = unitMeters()
        nextMarkM = unitM
        halfMarkDone = false
        lastSplitElapsed = 0.0
        lastSplitDistance = 0.0
        splitPacesSec.clear()

        inClimb = false
        climbStartAt = 0L
        climbPeakGrade = 0.0
        climbPreSpeed = 0.0
        climbMinSpeed = Double.MAX_VALUE
        climbPeakHr = 0
        pendingConquestAt = 0L
        pendingConquestGrade = 0.0
        pendingConquestHeld = false
        pendingConquestSpeed = 0.0
        pendingConquestLastBig = false
        recoveryArmedAt = 0L
        recoveryPeakHr = 0
        recoveryFiredForClimb = false

        bucketMinute = -1
        bucketSamples = 0
        bucketSpeedSum = 0.0
        bucketGradeSum = 0.0
        bucketHrSum = 0
        bucketHrCount = 0
        minuteHistory.clear()
        lastDriftHr = 0

        dropSince = 0L
        cruiseSpeed = 0.0
        zoneLowSince = 0L
        zoneHighSince = 0L
        lastZoneHighHr = 0

        awaitingSince = 0L
        awaitingKind = ""
        said.clear()
    }

    @Synchronized fun hush() {
        awaitingSince = 0L
        awaitingKind = ""
    }

    /** Record an external HA reply (for round-trip logging & history). */
    @Synchronized fun heard(line: String): Long {
        val took = if (awaitingSince == 0L) -1L else clock() - awaitingSince
        awaitingSince = 0L
        awaitingKind = ""
        if (line.isNotBlank() && said.lastOrNull() != line) {
            said.addLast(line)
            while (said.size > 6) said.removeFirst()
        }
        return took
    }

    /**
     * Observe one telemetry frame and return a [Moment] if something genuinely
     * worth saying just happened.
     */
    fun observe(s: Snapshot): Moment? {
        val now = clock()
        val was = lastSession
        lastSession = s.session

        if (s.session == Session.WELCOME) {
            if (was != Session.WELCOME) reset()
            return null
        }
        if ((s.session == Session.WARMUP || s.session == Session.ACTIVE) &&
            (was == Session.WELCOME || was == Session.SUMMARY)
        ) {
            reset()
        }
        if (was == Session.ACTIVE && s.session == Session.PAUSED) {
            pausedAt = now
        }

        // Safety key out or coach turned off: never interrupt.
        if (s.dmk || !config.enabled) return null

        // Background trackers always run during ACTIVE even if no line fires this frame.
        if (s.session == Session.ACTIVE) {
            updateTrackers(s, now)
        }

        val moment = detect(s, was, now) ?: return null
        if (!allowed(moment.kind, now)) return null

        recordSpoken(moment, now)
        return moment
    }

    /**
     * A line from outside the console: the phone's form coach. It goes through
     * the same gaps as the console's own lines, so the two never talk over
     * each other. Null when it isn't the moment; the phone tries again later.
     */
    @Synchronized fun offer(kind: String, line: String, detail: String, s: Snapshot): Moment? {
        if (s.dmk || !config.enabled || s.session != Session.ACTIVE) return null
        val now = clock()
        if (!allowed(kind, now)) return null
        val m = Moment(kind, line, detail)
        recordSpoken(m, now)
        return m
    }

    /**
     * Build a closing line on demand (e.g. when the user ends a free run or stops
     * before 98% of a plan). Returns empty string if the session was too short
     * to summarise.
     */
    fun closingLine(s: Snapshot): String {
        if (!config.enabled) return ""
        if (s.elapsed * 1000.0 < SUMMARY_MIN_MS) return ""
        return buildSummaryLine(s)
    }

    /**
     * JSON payload sent to Home Assistant on `stride/treadmill/event`.
     *
     * Carries `line` (the console's own ready-to-speak line) so HA can either
     * synthesise voice directly via TTS without an LLM, or optionally rewrite it.
     */
    @Synchronized fun payload(m: Moment, s: Snapshot): String {
        val history = JSONArray()
        for (line in said) history.put(line)
        return JSONObject()
            .put("kind", m.kind)
            .put("line", m.line)
            .put("spoken", toSpoken(m.line))
            .put("detail", m.detail)
            .put("voice", config.voice)
            .put("units", if (config.imperial) "mi" else "km")
            .put("workout", s.workout)
            .put("elapsed", s.elapsed.roundToLong())
            .put("distance", s.distance.roundToLong())
            .put("speed", round1(s.speed))
            .put("avg_speed", round1(s.avgSpeed))
            .put("incline", round1(s.incline))
            .put("calories", s.calories.roundToLong())
            .put("pulse", s.pulse)
            .put("avg_pulse", s.avgPulse)
            .put("max_pulse", s.maxPulse)
            .put("hr_max", s.hrMax)
            .put("hr_zone", if (s.hrMax > 0 && s.pulse > 0) zoneOf(s.pulse.toDouble() / s.hrMax) else 0)
            .put("who", s.who)
            .put("plan", s.plan)
            .put("segment_label", s.segmentLabel)
            .put("segment", s.segment)
            .put("segments", s.segments)
            .put("suggest_pace", round1(s.suggestPace))
            .put("said", history)
            .toString()
    }

    // -------------------------------------------------------------------------
    // Background physiological & terrain trackers
    // -------------------------------------------------------------------------

    private fun updateTrackers(s: Snapshot, now: Long) {
        val moving = s.speed > 0.5 && s.ramping.isEmpty()
        val inCooldownSeg = isCooldownSegment(s)

        // Track cruise speed (EMA of active non-climb, non-cooldown speed)
        if (moving && !inCooldownSeg && s.incline < STEEP_GRADE) {
            cruiseSpeed = if (cruiseSpeed == 0.0) s.speed else cruiseSpeed * 0.992 + s.speed * 0.008
        }

        // --- Climb state & post-climb recovery ---
        if (moving && s.incline >= HILL_CONQUER_GRADE && !inCooldownSeg) {
            if (!inClimb) {
                inClimb = true
                climbStartAt = now
                climbPeakGrade = s.incline
                climbPreSpeed = if (cruiseSpeed > 0.5) cruiseSpeed else s.speed
                climbMinSpeed = s.speed
                climbPeakHr = s.pulse
            } else {
                if (s.incline > climbPeakGrade) climbPeakGrade = s.incline
                if (s.speed < climbMinSpeed) climbMinSpeed = s.speed
                if (s.pulse > climbPeakHr) climbPeakHr = s.pulse
            }
        } else if (inClimb && s.incline <= climbPeakGrade - 2.0) {
            val dur = now - climbStartAt
            if (dur >= HILL_CONQUER_MIN_MS) {
                pendingConquestAt = now + HILL_CONQUER_DELAY_MS
                pendingConquestGrade = climbPeakGrade
                pendingConquestHeld = climbMinSpeed >= climbPreSpeed - 0.45 && climbPreSpeed >= 4.0
                pendingConquestSpeed = climbMinSpeed
                pendingConquestLastBig = s.segments > 0 && s.remainingSteepClimbs == 0
                if (climbPeakHr >= RECOVERY_MIN_PEAK_BPM) {
                    recoveryArmedAt = now
                    recoveryPeakHr = climbPeakHr
                    recoveryFiredForClimb = false
                }
            }
            inClimb = false
        }

        // --- 1-minute bucketed history for cardiac drift ---
        if (moving && !inCooldownSeg) {
            val min = (s.elapsed / 60.0).toInt()
            if (bucketMinute == -1) {
                bucketMinute = min
            } else if (min > bucketMinute) {
                if (bucketSamples >= 10 && bucketHrCount >= 5) {
                    minuteHistory.addLast(
                        MinuteSample(
                            minute = bucketMinute,
                            speed = bucketSpeedSum / bucketSamples,
                            incline = bucketGradeSum / bucketSamples,
                            pulse = (bucketHrSum.toDouble() / bucketHrCount).roundToInt(),
                        )
                    )
                    while (minuteHistory.size > 25) minuteHistory.removeFirst()
                }
                bucketMinute = min
                bucketSamples = 0
                bucketSpeedSum = 0.0
                bucketGradeSum = 0.0
                bucketHrSum = 0
                bucketHrCount = 0
            }
            bucketSamples++
            bucketSpeedSum += s.speed
            bucketGradeSum += s.incline
            if (s.pulse > 0) {
                bucketHrSum += s.pulse
                bucketHrCount++
            }
        }
    }

    // -------------------------------------------------------------------------
    // Signal detection (ordered by priority)
    // -------------------------------------------------------------------------

    private fun detect(s: Snapshot, was: Int, now: Long): Moment? {
        // 1. Opening briefing (once per workout)
        if (!openingSent && s.session != Session.WELCOME) {
            if (s.plan.isNotEmpty()) {
                openingSent = true
                openingSentAt = now
                return buildOpeningPlan(s)
            } else if (s.session == Session.ACTIVE && s.elapsed >= 15.0) {
                openingSent = true
                openingSentAt = now
                return buildOpeningFree(s)
            }
        }

        // 2. Phase transitions
        if (was == Session.WARMUP && s.session == Session.ACTIVE) {
            // Avoid double-speaking if the opening briefing just fired seconds ago.
            if (now - openingSentAt >= 30_000L) {
                return buildWarmupDone()
            }
        }
        if (s.session == Session.COOLDOWN) return detectCoolDown(s)
        if (was == Session.COOLDOWN && (s.session == Session.ACTIVE || s.session == Session.WARMUP)) {
            // Changed their mind. The next cool-down starts afresh, and so does
            // the closing line.
            resetCoolDown()
            summarySent = false
            return null
        }
        if (was == Session.PAUSED && s.session == Session.ACTIVE) {
            val held = (now - pausedAt) / 1000L
            if (pausedAt > 0L && held >= 30L) {
                return buildResumed(s, held)
            }
        }

        if (s.session != Session.ACTIVE) return null

        // 3. Closing summary (pre-built at 98% of a timed plan / route)
        // Intervals close with a real cool-down, which has its own summary.
        if (!summarySent && s.interval.isEmpty() && s.segments > 0 && s.planTotalSec > 0.0 && !s.planLoops &&
            s.elapsed * 1000.0 >= SUMMARY_MIN_MS &&
            s.planElapsed >= s.planTotalSec * SUMMARY_AT
        ) {
            summarySent = true
            val line = buildSummaryLine(s)
            return Moment("summary", line, "workout closing summary", priority = 3)
        }

        // 4. Terrain lookahead (highest in-workout value!)
        if (s.segments > 0 && s.segment != lastSegment) {
            lastSegment = s.segment
            warnedFor = 0
        }
        val leadM = if (s.speed > 0.5) (s.speed / 3.6) * config.voiceLeadSec else 0.0
        val lookahead = if (s.segmentLeftIsDistance) {
            LOOKAHEAD_M + leadM
        } else {
            LOOKAHEAD_S + config.voiceLeadSec
        }
        val enteringCooldownSeg = s.nextLabel.contains("cool", ignoreCase = true)
        val deltaGrade = abs(s.nextIncline - s.targetIncline)
        val worthSaying = if (s.segmentLeftIsDistance) {
            abs(s.nextIncline - spokenIncline) >= SEGMENT_MIN_CHANGE_ROUTE
        } else {
            enteringCooldownSeg || deltaGrade >= SEGMENT_MIN_CHANGE_PLAN || s.nextIncline >= 5.0
        }

        if (s.segments > 0 && s.nextLabel.isNotEmpty() && worthSaying &&
            s.segmentLeft in 0.0..lookahead && warnedFor != s.segment &&
            allowed("segment", now)
        ) {
            warnedFor = s.segment
            spokenIncline = s.nextIncline
            return buildSegmentLookahead(s, enteringCooldownSeg)
        }

        // 5. Hill conquered (earned praise ~20s after cresting a steep climb)
        if (pendingConquestAt > 0L) {
            if (config.talk == TALK_SPARING || now > pendingConquestAt + HILL_CONQUER_EXPIRE_MS) {
                pendingConquestAt = 0L
            } else if (now >= pendingConquestAt && allowed("hill_conquered", now)) {
                pendingConquestAt = 0L
                if (pendingConquestHeld || pendingConquestLastBig) {
                    return buildHillConquered(
                        grade = pendingConquestGrade,
                        heldPace = pendingConquestHeld,
                        speedKph = pendingConquestSpeed,
                        lastBig = pendingConquestLastBig,
                        wasSteepest = s.planPeakIncline > 0.0 && pendingConquestGrade >= s.planPeakIncline - 0.5,
                    )
                }
            }
        }

        // 6. Halfway landmark (with projection & ghost comparison against history)
        if (!halfwaySent && s.interval.isEmpty() && s.segments > 0 && !s.planLoops &&
            ((!s.segmentLeftIsDistance && s.planTotalSec >= 1200.0) ||
                (s.segmentLeftIsDistance && s.planTotalSec >= 2000.0)) &&
            s.planElapsed >= s.planTotalSec * 0.50 &&
            s.planElapsed <= s.planTotalSec * 0.58 &&
            allowed("halfway", now)
        ) {
            halfwaySent = true
            return buildHalfway(s)
        }

        // 7. Final stretch / closing target (normal & chatty; timed plans >= 15 min)
        if (!finalStretchSent && s.interval.isEmpty() && config.talk != TALK_SPARING &&
            s.segments > 0 && !s.segmentLeftIsDistance &&
            !s.planLoops && s.planTotalSec >= 900.0 && !isCooldownSegment(s)
        ) {
            val leftTotal = s.planTotalSec - s.planElapsed
            val nextIsCooldown = s.segment == s.segments - 1 &&
                s.nextLabel.contains("cool", ignoreCase = true)
            val beforeLongCooldown = nextIsCooldown && s.segmentLeft in 90.0..150.0
            val nearEndNoCooldown = !nextIsCooldown && s.segment < s.segments &&
                leftTotal in 180.0..(if (s.planTotalSec >= 1800.0) 320.0 else 210.0)
            if ((beforeLongCooldown || nearEndNoCooldown) && allowed("final_stretch", now)) {
                finalStretchSent = true
                return buildFinalStretch(s, leftTotal, beforeLongCooldown)
            }
        }

        // 8. Distance milestones (with real split timing!)
        val milestoneMoment = checkMilestones(s, now)
        if (milestoneMoment != null) return milestoneMoment

        // Everything below is advisory/physiological — suppressed in sparing mode,
        // during ramps, or during cool-down.
        // Pace advice makes no sense against speeds that change every few minutes.
        if (config.talk == TALK_SPARING || s.interval.isNotEmpty()) return null
        val moving = s.speed > 0.5 && s.ramping.isEmpty()
        val inCooldown = isCooldownSegment(s)
        if (!moving || inCooldown) {
            dropSince = 0L
            zoneLowSince = 0L
            zoneHighSince = 0L
            return null
        }

        // 9. Post-climb 1-minute HR recovery (strong fitness indicator)
        if (recoveryArmedAt > 0L && !recoveryFiredForClimb && s.pulse > 0) {
            val sinceCrest = now - recoveryArmedAt
            if (sinceCrest > RECOVERY_WINDOW_MAX_MS) {
                recoveryArmedAt = 0L
            } else if (sinceCrest >= RECOVERY_WINDOW_MIN_MS && s.speed >= 3.0 &&
                allowed("hr_recovery", now)
            ) {
                val drop = recoveryPeakHr - s.pulse
                if (drop >= RECOVERY_MIN_DROP_BPM) {
                    recoveryFiredForClimb = true
                    recoveryArmedAt = 0L
                    return buildHrRecovery(drop, s.pulse)
                }
            }
        }

        // 10. Cardiac drift (same speed & incline, HR crept up >= 10 bpm over 12+ min)
        val driftMoment = checkCardiacDrift(s, now)
        if (driftMoment != null) return driftMoment

        // 11. Intensity-aware HR zones (running vs walking, never nagging on hills)
        val zoneMoment = checkZones(s, now)
        if (zoneMoment != null) return zoneMoment

        // 12. Pace drop (only on flat/gentle ground, never during cooldown or climbs)
        if (s.incline < 3.0 && cruiseSpeed > 2.5 && s.elapsed >= 180.0) {
            if (s.speed < cruiseSpeed * DROP_RATIO) {
                if (dropSince == 0L) dropSince = now
                if (now - dropSince >= DROP_HOLD_MS) {
                    dropSince = 0L
                    if (config.talk == TALK_CHATTY || s.speed < cruiseSpeed * 0.78) {
                        return buildPaceDrop(s)
                    }
                }
            } else {
                dropSince = 0L
            }
        } else {
            dropSince = 0L
        }

        return null
    }

    private fun checkMilestones(s: Snapshot, now: Long): Moment? {
        val unitM = unitMeters()

        // Optional 500 m / 0.5 mi first mark ONLY on free runs in normal/chatty mode.
        if (!halfMarkDone && s.plan.isEmpty() && config.talk != TALK_SPARING &&
            s.distance >= unitM * 0.5 && s.distance < unitM
        ) {
            halfMarkDone = true
            if (config.milestones) {
                val label = if (config.imperial) "Half a mile" else "500 m"
                return Moment(
                    "milestone",
                    voiceLine(
                        supportive = "$label in — pace at ${fmtSpeed(s.speed)}. Settling nicely.",
                        drill = "$label down. Pace ${fmtSpeed(s.speed)}. Keep building.",
                        data = "$label — ${fmtSpeed(s.speed)}${hrSuffix(s)}.",
                        zen = "$label passed. Find your breath.",
                    ),
                    "passed $label",
                    priority = 2,
                )
            }
        }

        if (s.distance < nextMarkM) return null

        val reachedM = nextMarkM
        val markIndex = (reachedM / unitM).roundToInt()
        nextMarkM = (markIndex + 1) * unitM
        halfMarkDone = true

        // Always record split accurately even if milestone speech is muted or suppressed.
        val distDelta = s.distance - lastSplitDistance
        val timeDelta = s.elapsed - lastSplitElapsed
        var thisSplitSec = 0.0
        var prevSplitSec = 0.0
        if (distDelta >= unitM * 0.85 && timeDelta > 30.0) {
            thisSplitSec = timeDelta * (unitM / distDelta)
            prevSplitSec = splitPacesSec.lastOrNull() ?: 0.0
            splitPacesSec.add(thisSplitSec)
        }
        lastSplitElapsed = s.elapsed
        lastSplitDistance = s.distance

        if (!config.milestones) return null
        // Sparing mode: every 2 km (metric) or every 1 mi (imperial).
        if (config.talk == TALK_SPARING && !config.imperial && markIndex % 2 != 0) return null
        // Don't stack right on top of a segment lookahead or halfway callout.
        if (now - lastSegmentSpokeAt < 35_000L) return null
        if (s.segments > 0 && s.segmentLeft in 0.0..(LOOKAHEAD_S + 15.0)) return null

        return buildMilestone(s, markIndex, thisSplitSec, prevSplitSec)
    }

    private fun checkCardiacDrift(s: Snapshot, now: Long): Moment? {
        if (s.pulse <= 0 || minuteHistory.size < DRIFT_LOOKBACK_MIN + 2) return null
        val lastAt = kindLastAt["cardiac_drift"] ?: 0L
        if (lastAt > 0L && now - lastAt < DRIFT_GAP_MS) return null

        val recent = minuteHistory.takeLast(2)
        val earlierIdx = minuteHistory.size - 1 - DRIFT_LOOKBACK_MIN
        if (earlierIdx < 1) return null
        val earlier = listOf(minuteHistory.elementAt(earlierIdx - 1), minuteHistory.elementAt(earlierIdx))

        val rSpeed = recent.map { it.speed }.average()
        val eSpeed = earlier.map { it.speed }.average()
        val rGrade = recent.map { it.incline }.average()
        val eGrade = earlier.map { it.incline }.average()
        val rHr = recent.map { it.pulse }.average()
        val eHr = earlier.map { it.pulse }.average()

        if (rSpeed < 4.0 || eSpeed < 4.0) return null
        if (abs(rSpeed - eSpeed) > DRIFT_SPEED_TOL_KPH) return null
        if (abs(rGrade - eGrade) > DRIFT_GRADE_TOL) return null

        // "Same pace" has to be true of the whole stretch and of right now. On
        // 23 December 2026 a real rise at 10 km/h was announced just after the
        // belt had been turned down, as "same 8.0 km/h pace".
        if (abs(s.speed - eSpeed) > DRIFT_SPEED_TOL_KPH) return null
        for (i in earlierIdx - 1 until minuteHistory.size) {
            val m = minuteHistory.elementAt(i)
            if (abs(m.speed - eSpeed) > DRIFT_SPEED_TOL_KPH) return null
            if (abs(m.incline - eGrade) > DRIFT_GRADE_TOL) return null
        }

        val drift = (rHr - eHr).roundToInt()
        if (drift !in DRIFT_MIN_BPM..DRIFT_MAX_BPM) return null
        // Verify gradual rise rather than a sudden strap glitch: midpoint shouldn't
        // sit far below earlier or far above recent.
        val midIdx = (earlierIdx + minuteHistory.size - 1) / 2
        val midHr = minuteHistory.elementAt(midIdx).pulse
        if (midHr < eHr - 4.0) return null
        // Don't re-fire unless HR has climbed meaningfully above the last drift callout.
        if (lastDriftHr > 0 && rHr < lastDriftHr + 6.0) return null
        if (!allowed("cardiac_drift", now)) return null

        lastDriftHr = rHr.roundToInt()
        val ease = (s.speed - 0.4).coerceAtLeast(1.0)
        return Moment(
            "cardiac_drift",
            voiceLine(
                supportive = "Same ${fmtSpeed(s.speed)} pace, HR's drifted +$drift bpm over $DRIFT_LOOKBACK_MIN min — ease to ${fmtSpeed(ease)} to stay aerobic, or hold it.",
                drill = "HR up $drift bpm at ${fmtSpeed(s.speed)}. Hold your form or trim to ${fmtSpeed(ease)}.",
                data = "Cardiac drift: +$drift bpm over $DRIFT_LOOKBACK_MIN min at steady ${fmtSpeed(s.speed)} (${rHr.roundToInt()} bpm).",
                zen = "Heart rate has risen $drift beats at the same pace. Deepen the breath or soften slightly.",
            ),
            "cardiac drift +$drift bpm at steady ${round1(s.speed)} km/h",
            priority = 2,
        )
    }

    private fun checkZones(s: Snapshot, now: Long): Moment? {
        if (s.pulse <= 0 || s.hrMax <= 0 || s.elapsed < HR_SETTLED_AFTER_S) {
            zoneLowSince = 0L
            zoneHighSince = 0L
            return null
        }

        val share = s.pulse.toDouble() / s.hrMax
        val running = isRunning(s)
        val ceil = if (running) RUN_ZONE_CEIL else WALK_ZONE_CEIL
        val holdMs = if (running) ZONE_HOLD_RUN_MS else ZONE_HOLD_WALK_MS

        // High HR: never nag mid-climb (incline >= 4%), and cap frequency per run.
        if (share >= ceil && s.incline < STEEP_GRADE) {
            zoneLowSince = 0L
            if (zoneHighSince == 0L) zoneHighSince = now
            val count = kindCount["zone_high"] ?: 0
            if (now - zoneHighSince >= holdMs &&
                count < ZONE_MAX_PER_RUN &&
                (lastZoneHighHr == 0 || s.pulse >= lastZoneHighHr + 3 || count == 0)
            ) {
                zoneHighSince = 0L
                lastZoneHighHr = s.pulse
                val suggest = (s.speed - ZONE_NUDGE_KPH).coerceAtLeast(1.0)
                return Moment(
                    "zone_high",
                    voiceLine(
                        supportive = "${s.pulse} bpm sustained on flat ground — lengthen your breath, or trim to ${fmtSpeed(suggest)} if you want headroom.",
                        drill = "${s.pulse} bpm redline. Control the breathing or drop to ${fmtSpeed(suggest)}.",
                        data = "${s.pulse} bpm (${(share * 100).roundToInt()}% max) for ${holdMs / 1000}s. ${fmtSpeed(suggest)} will pull it back.",
                        zen = "${s.pulse} beats. Drop the shoulders, exhale longer — ${fmtSpeed(suggest)} is there if you want it.",
                    ),
                    "sustained high HR ${s.pulse} bpm (${(share * 100).roundToInt()}% max)",
                    priority = 1,
                )
            }
        } else if (share < WALK_ZONE_FLOOR && !running && s.incline >= 0.0) {
            zoneHighSince = 0L
            if (zoneLowSince == 0L) zoneLowSince = now
            val count = kindCount["zone_low"] ?: 0
            if (now - zoneLowSince >= ZONE_LOW_HOLD_MS && count < ZONE_MAX_PER_RUN) {
                zoneLowSince = 0L
                val suggest = s.speed + ZONE_NUDGE_KPH
                return Moment(
                    "zone_low",
                    voiceLine(
                        supportive = "Sitting easy at ${s.pulse} bpm — nudge to ${fmtSpeed(suggest)} if you want aerobic work.",
                        drill = "HR at ${s.pulse}. Too easy — push up to ${fmtSpeed(suggest)}.",
                        data = "${s.pulse} bpm (${(share * 100).roundToInt()}% max, below Z2). Try ${fmtSpeed(suggest)}.",
                        zen = "Easy effort at ${s.pulse} beats. Add a touch of pace to ${fmtSpeed(suggest)} if it feels right.",
                    ),
                    "low HR ${s.pulse} bpm (${(share * 100).roundToInt()}% max)",
                    priority = 1,
                )
            }
        } else {
            zoneLowSince = 0L
            zoneHighSince = 0L
        }

        return null
    }

    // -------------------------------------------------------------------------
    // Message builders (concise, specific, voice-styled, zero fluff)
    // -------------------------------------------------------------------------

    private fun buildOpeningPlan(s: Snapshot): Moment {
        val len = if (s.planClimbM > 0.0) {
            "${fmtDistShort(s.planTotalSec)}, ${s.planClimbM.roundToInt()} m climb"
        } else if (s.planTotalSec > 0.0) {
            "${(s.planTotalSec / 60.0).roundToInt()} min"
        } else ""
        val peak = if (s.planPeakIncline >= 4.0) ", peaks at ${fmtGrade(s.planPeakIncline)}" else ""
        val last = baseline.samePlanLast
        val bench = if (last != null) {
            " Last time: ${fmtDistExact(last.distance)} at ${fmtSpeed(last.avgSpeed)}."
        } else ""

        // An open workout has no length to give.
        val about = "$len$peak".removePrefix(", ")
        val name = if (about.isEmpty()) s.plan else "${s.plan}, $about"
        val line = voiceLine(
            supportive = "$name.$bench Ease in and let the legs warm.",
            drill = "$name.$bench Warm up sharp and stay ready.",
            data = "$name.$bench Baseline set — building in.",
            zen = "$name. Start loose, find an easy breath.",
        )
        return Moment("opening", line, "opening briefing for ${s.plan}", priority = 3)
    }

    private fun buildOpeningFree(s: Snapshot): Moment {
        val week = if (baseline.runsThisWeek >= 2) " Session ${baseline.runsThisWeek + 1} this week." else ""
        val line = voiceLine(
            supportive = "Rolling at ${fmtSpeed(s.speed)}.$week Settle into your rhythm.",
            drill = "Moving at ${fmtSpeed(s.speed)}.$week Lock in.",
            data = "Open session at ${fmtSpeed(s.speed)}.$week Splits tracking.",
            zen = "Underway at ${fmtSpeed(s.speed)}. Let the stride settle.",
        )
        return Moment("opening", line, "free session opening", priority = 3)
    }

    private fun buildWarmupDone(): Moment {
        val line = voiceLine(
            supportive = "Warm-up done — bring it up to your working pace.",
            drill = "Warm-up's over. Dial in your pace.",
            data = "Warm-up complete. Main session clock running.",
            zen = "Legs are warm. Step gently into the work.",
        )
        return Moment("warmup_done", line, "warm-up finished", priority = 3)
    }

    private fun buildCooldown(s: Snapshot): Moment {
        val line = voiceLine(
            supportive = "Cool down — ${fmtDistExact(s.distance)} in the bank at ${fmtSpeed(s.avgSpeed)} avg. Let it unwind.",
            drill = "Work's done — ${fmtDistExact(s.distance)} at ${fmtSpeed(s.avgSpeed)}. Walk it out.",
            data = "Cool down: ${fmtDistExact(s.distance)}, avg ${fmtSpeed(s.avgSpeed)}${hrAvgSuffix(s)}.",
            zen = "Ease it back. ${fmtDistExact(s.distance)} done — let the breath settle.",
        )
        return Moment("cooldown", line, "entering cooldown", priority = 3)
    }

    private fun buildResumed(s: Snapshot, pausedSec: Long): Moment {
        val left = if (s.segments > 0 && !s.segmentLeftIsDistance && s.planTotalSec > s.planElapsed) {
            " ${fmtDuration(s.planTotalSec - s.planElapsed)} left."
        } else ""
        val line = voiceLine(
            supportive = "Back moving after ${pausedSec}s.$left Ease back into stride.",
            drill = "Back on it.$left Pick up where you left off.",
            data = "Resumed (${pausedSec}s pause).$left",
            zen = "Moving again.$left Let the rhythm return.",
        )
        return Moment("resumed", line, "resumed after ${pausedSec}s pause", priority = 3)
    }

    private fun buildSegmentLookahead(s: Snapshot, enteringCooldown: Boolean): Moment {
        val where = if (s.segmentLeftIsDistance) {
            val leadM = if (s.speed > 0.5) (s.speed / 3.6) * config.voiceLeadSec else 0.0
            val adjM = (s.segmentLeft - leadM).roundToInt().coerceAtLeast(10)
            "in $adjM m"
        } else {
            val adjS = (s.segmentLeft - config.voiceLeadSec).roundToInt().coerceAtLeast(5)
            "in $adjS s"
        }
        val dur = formatNextDuration(s)
        val durClause = if (dur.isNotEmpty()) " for $dur" else ""
        val gradeStr = fmtGrade(s.nextIncline)

        if (enteringCooldown) {
            val line = voiceLine(
                supportive = "Cool down $where — flat$durClause. Ease back whenever you're ready.",
                drill = "Cool down $where$durClause. You earned it — bring it down.",
                data = "Final segment (Cool down) $where — 0%$durClause.",
                zen = "Flat ground $where$durClause. Soften the pace and unwind.",
            )
            return Moment("segment", line, "approaching cool down $where", priority = 3)
        }

        val rising = s.nextIncline > s.targetIncline + 0.4
        val dropping = s.nextIncline < s.targetIncline - 0.4
        val steepSpike = rising && s.nextIncline >= 6.0 && !s.segmentLeftIsDistance &&
            s.nextDuration in 1.0..120.0
        val segN = kindCount["segment"] ?: 0

        val line = when {
            steepSpike -> voiceLine(
                supportive = "$gradeStr climb $where — only $dur. Shorten the stride and stay tall.",
                drill = "$gradeStr wall $where — $dur only. Quick feet, lean in.",
                data = "Spike: $gradeStr $where ($dur). Expect HR climb; shorten cadence.",
                zen = "$gradeStr rising $where for $dur. Light, quick steps.",
            )
            rising && s.nextIncline >= 4.0 -> voiceLine(
                supportive = if (segN % 2 == 0)
                    "$gradeStr climb $where$durClause. Settle your breathing early."
                else
                    "Climbing to $gradeStr $where$durClause — short steps, steady rhythm.",
                drill = if (segN % 2 == 0)
                    "Climbing to $gradeStr $where$durClause. Hold your posture."
                else
                    "Up to $gradeStr $where$durClause. Lean in and work.",
                data = "Grade up to $gradeStr $where ($dur). Steady effort over speed.",
                zen = "Ground lifts to $gradeStr $where$durClause. Breathe into the hill.",
            )
            rising -> voiceLine(
                supportive = if (segN % 2 == 0)
                    "Tilts up to $gradeStr $where$durClause — easy rise, keep your rhythm."
                else
                    "Rising to $gradeStr $where$durClause — stay relaxed in the shoulders.",
                drill = if (segN % 2 == 0)
                    "Up to $gradeStr $where$durClause. Don't drop pace."
                else
                    "Grade climbs to $gradeStr $where$durClause. Stay on it.",
                data = "Incline to $gradeStr $where ($dur).",
                zen = "Gentle lift to $gradeStr $where$durClause.",
            )
            dropping && s.nextIncline < 0.0 -> voiceLine(
                supportive = if (segN % 2 == 0)
                    "Downhill to $gradeStr $where$durClause — let the legs open up."
                else
                    "Drops downhill to $gradeStr $where$durClause — shake the legs loose.",
                drill = "Drop to $gradeStr $where$durClause. Let it roll.",
                data = "Descent to $gradeStr $where ($dur) — recovery window.",
                zen = "Downhill $where to $gradeStr$durClause. Let gravity help.",
            )
            dropping -> voiceLine(
                supportive = if (segN % 2 == 0)
                    "Easing to $gradeStr $where$durClause — recover while moving."
                else
                    "Drops back to $gradeStr $where$durClause — let the breathing settle.",
                drill = if (segN % 2 == 0)
                    "Drops to $gradeStr $where$durClause. Hold pace and catch your breath."
                else
                    "Back down to $gradeStr $where$durClause. Keep the legs turning.",
                data = "Grade eases to $gradeStr $where ($dur).",
                zen = "Ground settles to $gradeStr $where$durClause. Exhale.",
            )
            else -> voiceLine(
                supportive = "Holds at $gradeStr $where$durClause.",
                drill = "Staying at $gradeStr $where$durClause. Stay sharp.",
                data = "Next segment: $gradeStr $where ($dur).",
                zen = "Steady at $gradeStr $where$durClause.",
            )
        }
        return Moment("segment", line, "next segment $gradeStr $where ($dur)", priority = 3)
    }

    private fun buildHillConquered(
        grade: Double,
        heldPace: Boolean,
        speedKph: Double,
        lastBig: Boolean,
        wasSteepest: Boolean,
    ): Moment {
        val g = fmtGrade(grade)
        val spd = fmtSpeed(speedKph)
        val climbLabel = if (wasSteepest) "steepest climb" else "last big climb"
        val line = when {
            lastBig && heldPace -> voiceLine(
                supportive = "Held $spd straight over that $g climb — $climbLabel is behind you.",
                drill = "$g done at $spd. ${climbLabel.replaceFirstChar { it.uppercase() }} beaten — finish strong.",
                data = "${climbLabel.replaceFirstChar { it.uppercase() }} ($g) cleared holding $spd. No major grades left.",
                zen = "$g behind you, pace unbroken. Easier ground ahead.",
            )
            lastBig -> voiceLine(
                supportive = "That's the $climbLabel ($g) done — easier ground from here.",
                drill = "$g conquered. All easier from here — open it up.",
                data = "${climbLabel.replaceFirstChar { it.uppercase() }} ($g) complete. Remainder is lower grade.",
                zen = "Over the crest of $g. Let the legs loosen.",
            )
            else -> voiceLine(
                supportive = "Held $spd right over that $g climb — strong.",
                drill = "Crushed $g at $spd. Keep rolling.",
                data = "$g climb cleared at $spd with no pace drop.",
                zen = "Steady at $spd across $g. Clean work.",
            )
        }
        return Moment("hill_conquered", line, "cleared $g climb", priority = 2)
    }

    private fun buildHrRecovery(dropBpm: Int, nowBpm: Int): Moment {
        val line = voiceLine(
            supportive = "HR dropped $dropBpm bpm in a minute off that hill — recovery's sharp today.",
            drill = "Down $dropBpm bpm in 60s without stopping. Engine's strong.",
            data = "1-min moving HRR: -$dropBpm bpm (now $nowBpm bpm).",
            zen = "Heart rate settled $dropBpm beats in a minute. Clean recovery.",
        )
        return Moment("hr_recovery", line, "HR dropped $dropBpm bpm in 1 min to $nowBpm", priority = 2)
    }

    private fun buildHalfway(s: Snapshot): Moment {
        val projM = if (s.segmentLeftIsDistance) {
            s.planTotalSec
        } else if (s.planElapsed > 0.0) {
            s.distance * (s.planTotalSec / s.planElapsed)
        } else 0.0

        val last = baseline.samePlanLast
        val vsLast = if (last != null && !s.segmentLeftIsDistance && projM > 0.0) {
            val diffM = projM - last.distance
            when {
                diffM >= 80.0 -> " (${fmtDistDelta(diffM)} ahead of last time)"
                diffM <= -80.0 -> " (${fmtDistDelta(-diffM)} behind last time)"
                else -> " (matching last time)"
            }
        } else ""

        val projText = if (!s.segmentLeftIsDistance && projM > 500.0) {
            ", on pace for ${fmtDistShort(projM)}$vsLast"
        } else ""

        val line = voiceLine(
            supportive = "Halfway — ${fmtDistExact(s.distance)} down$projText.",
            drill = "Halfway: ${fmtDistExact(s.distance)}$projText. Time to own the second half.",
            data = "50% mark: ${fmtDistExact(s.distance)}, avg ${fmtSpeed(s.avgSpeed)}$projText.",
            zen = "Halfway home — ${fmtDistExact(s.distance)} done. Second half is yours.",
        )
        return Moment("halfway", line, "halfway at ${fmtDistExact(s.distance)}", priority = 2)
    }

    private fun buildFinalStretch(
        s: Snapshot,
        leftSec: Double,
        beforeCooldown: Boolean,
    ): Moment {
        val unitM = unitMeters()
        if (beforeCooldown) {
            val workLeft = fmtDuration(s.segmentLeft)
            // Estimate finish assuming working pace until cooldown, then gentle 75% cooldown pace.
            val cdSec = (leftSec - s.segmentLeft).coerceAtLeast(0.0)
            val estEndM = s.distance + (s.speed / 3.6) * s.segmentLeft + (s.speed * 0.75 / 3.6) * cdSec
            val last = baseline.samePlanLast
            val hook = if (last != null && estEndM >= last.distance - 100.0 && estEndM <= last.distance + 250.0) {
                " On track to beat last time's ${fmtDistExact(last.distance)}."
            } else ""
            val line = voiceLine(
                supportive = "Last $workLeft of work before cool down.$hook Finish this stretch strong.",
                drill = "$workLeft until cool down.$hook Empty the tank here.",
                data = "$workLeft working time left (est. ${fmtDistExact(estEndM)} total).$hook",
                zen = "$workLeft left before cool down.$hook Stay tall through the work.",
            )
            return Moment("final_stretch", line, "$workLeft until cool down", priority = 2)
        }

        val leftStr = fmtDuration(leftSec)
        val projectedEndM = s.distance + (s.speed / 3.6) * leftSec
        val nextWholeM = ((projectedEndM / unitM).toInt() + 1) * unitM
        val currentWholeM = (projectedEndM / unitM).toInt() * unitM

        val last = baseline.samePlanLast
        val targetHook = when {
            last != null && last.distance > s.distance &&
                last.distance <= projectedEndM + 250.0 && last.distance >= projectedEndM - 150.0 ->
                " ${fmtDistDelta(last.distance - s.distance)} to beat last time's ${fmtDistExact(last.distance)}."
            nextWholeM - projectedEndM in 1.0..(unitM * 0.14) ->
                " A small lift clears ${fmtWholeUnit((nextWholeM / unitM).roundToInt())}."
            projectedEndM - currentWholeM in 0.0..(unitM * 0.12) && currentWholeM > s.distance ->
                " Hold ${fmtSpeed(s.speed)} to clear ${fmtWholeUnit((currentWholeM / unitM).roundToInt())}."
            else -> ""
        }

        val line = voiceLine(
            supportive = "Last $leftStr.$targetHook Empty the tank cleanly.",
            drill = "$leftStr left.$targetHook Finish what you started.",
            data = "$leftStr remaining — projected ${fmtDistExact(projectedEndM)}.$targetHook",
            zen = "$leftStr to go.$targetHook Stay tall through the finish.",
        )
        return Moment("final_stretch", line, "$leftStr remaining", priority = 2)
    }

    private fun buildMilestone(
        s: Snapshot,
        markIndex: Int,
        splitSec: Double,
        prevSplitSec: Double,
    ): Moment {
        val markLabel = fmtWholeUnit(markIndex)
        val splitStr = if (splitSec > 0.0) fmtPace(splitSec) else fmtSpeed(s.avgSpeed)
        val diff = if (splitSec > 0.0 && prevSplitSec > 0.0) (prevSplitSec - splitSec).roundToInt() else 0

        val line = when {
            diff >= 6 -> voiceLine(
                supportive = "$markLabel — $splitStr split, ${diff}s faster than the last. Negative split working.",
                drill = "$markLabel in $splitStr — ${diff}s quicker. Keep turning the screw.",
                data = "$markLabel: $splitStr (-${diff}s vs prev)${hrSuffix(s)}.",
                zen = "$markLabel — $splitStr, flowing ${diff}s quicker.",
            )
            splitPacesSec.size >= 3 && abs(diff) <= 4 && splitSec > 0.0 -> voiceLine(
                supportive = "$markLabel — $splitStr split, dialed in to the second.",
                drill = "$markLabel: $splitStr. Metronome pacing.",
                data = "$markLabel: $splitStr (±${abs(diff)}s)${hrSuffix(s)}.",
                zen = "$markLabel at $splitStr. Steady as a clock.",
            )
            else -> {
                val hrBit = hrSuffix(s)
                voiceLine(
                    supportive = "$markLabel down — $splitStr split$hrBit.",
                    drill = "$markLabel: $splitStr$hrBit. Keep moving.",
                    data = "$markLabel (${fmtClock(s.elapsed)}): $splitStr$hrBit.",
                    zen = "$markLabel passed — $splitStr$hrBit.",
                )
            }
        }
        return Moment("milestone", line, "passed $markLabel (split $splitStr)", priority = 2)
    }

    private fun buildPaceDrop(s: Snapshot): Moment {
        val line = voiceLine(
            supportive = "Pace has drifted down to ${fmtSpeed(s.speed)} from ${fmtSpeed(cruiseSpeed)} — fine if you're backing off.",
            drill = "Dropped to ${fmtSpeed(s.speed)} from ${fmtSpeed(cruiseSpeed)}. Check your stride.",
            data = "Pace ${fmtSpeed(s.speed)} (-${fmtSpeedDelta(cruiseSpeed - s.speed)} vs cruise).",
            zen = "Pace has softened to ${fmtSpeed(s.speed)}. Take what you need.",
        )
        return Moment("pace_drop", line, "pace dropped to ${round1(s.speed)} km/h", priority = 1)
    }

    private fun buildSummaryLine(s: Snapshot): String {
        val dist = fmtDistExact(s.distance)
        val mins = (s.elapsed / 60.0).roundToInt()
        val last = baseline.samePlanLast

        // Pick the single most meaningful takeaway from this run.
        val insight = when {
            last != null && s.distance > last.distance + 80.0 &&
                s.avgPulse > 0 && last.avgPulse > 0 && s.avgPulse <= last.avgPulse - 2 ->
                "${fmtDistDelta(s.distance - last.distance)} further than last time at ${last.avgPulse - s.avgPulse} bpm lower"
            last != null && s.distance > last.distance + 80.0 ->
                "${fmtDistDelta(s.distance - last.distance)} further than last time's ${s.plan}"
            splitPacesSec.size >= 3 && splitPacesSec.last() <= splitPacesSec.first() - 8.0 ->
                "finished ${(splitPacesSec.first() - splitPacesSec.last()).roundToInt()}s/${unitShort()} faster than you started"
            s.elapsed >= 1200.0 && s.avgPulse > 0 && baseline.recentAvgPulse > 0 &&
                abs(s.avgSpeed - baseline.recentAvgSpeed) <= 0.4 &&
                (baseline.recentAvgPulse - s.avgPulse) in 4..18 ->
                "same pace as recent runs at ${baseline.recentAvgPulse - s.avgPulse} bpm lower"
            s.maxIncline >= 8.0 ->
                "handled ${fmtGrade(s.maxIncline)} and averaged ${fmtSpeed(s.avgSpeed)}"
            s.avgPulse > 0 ->
                "averaged ${fmtSpeed(s.avgSpeed)} at ${s.avgPulse} bpm"
            else ->
                "averaged ${fmtSpeed(s.avgSpeed)}"
        }

        val planTag = if (s.plan.isNotBlank()) " on ${s.plan}" else ""
        return voiceLine(
            supportive = "$dist in $mins min$planTag — $insight. Solid session.",
            drill = "$dist in $mins min — $insight. Job done.",
            data = "$dist / $mins min$planTag: $insight.",
            zen = "$dist in $mins min — $insight. Well moved.",
        )
    }

    // -------------------------------------------------------------------------
    // Cool-down
    // -------------------------------------------------------------------------

    private fun resetCoolDown() {
        coolStartSent = false
        coolMidSent = false
        coolEndSent = false
        coolPeakHr = 0
    }

    private fun detectCoolDown(s: Snapshot): Moment? {
        if (s.pulse > coolPeakHr) coolPeakHr = s.pulse
        if (!coolStartSent) {
            coolStartSent = true
            // The end of a last recovery is too short for both: the closing
            // line would talk over this one.
            val straightToSummary = s.phaseTotal > 0.0 && s.phaseTotal <= COOL_SUMMARY_S &&
                !summarySent && s.elapsed * 1000.0 >= SUMMARY_MIN_MS
            if (!straightToSummary) return buildCooldown(s)
        }
        if (s.phaseTotal <= 0.0) return null
        if (!coolMidSent && s.phaseLeft <= s.phaseTotal / 2.0) {
            coolMidSent = true
            if (config.talk != TALK_SPARING && s.phaseLeft > COOL_SUMMARY_S) return buildCoolMid(s)
        }
        if (!summarySent && s.phaseLeft <= COOL_SUMMARY_S && s.elapsed * 1000.0 >= SUMMARY_MIN_MS) {
            summarySent = true
            return Moment("summary", buildSummaryLine(s), "workout closing summary", priority = 3)
        }
        if (!coolEndSent && s.phaseLeft <= COOL_END_S + config.voiceLeadSec) {
            coolEndSent = true
            return buildCoolEnd()
        }
        return null
    }

    /** One thing worth taking away, the best available from this workout. */
    private fun buildCoolMid(s: Snapshot): Moment {
        val fell = if (s.pulse > 0) coolPeakHr - s.pulse else 0
        val line = when {
            fell >= COOL_HR_DROP_BPM -> voiceLine(
                supportive = "Heart rate is down $fell bpm since you eased off. Nice recovery.",
                drill = "Heart rate down $fell bpm already. Good engine.",
                data = "Recovery: $coolPeakHr to ${s.pulse} bpm, down $fell.",
                zen = "Your heart has settled by $fell beats. Keep breathing slowly.",
            )
            splitPacesSec.size >= 2 -> {
                val best = splitPacesSec.indices.minByOrNull { splitPacesSec[it] } ?: 0
                val which = "${unitShort()} ${best + 1}"
                val pace = fmtPace(splitPacesSec[best])
                voiceLine(
                    supportive = "Your quickest was $which, at $pace. Nicely done.",
                    drill = "Best split: $which at $pace. Beat it next time.",
                    data = "Fastest split: $which, $pace.",
                    zen = "You moved most freely in $which, at $pace.",
                )
            }
            s.maxIncline >= STEEP_GRADE -> voiceLine(
                supportive = "You took on ${fmtGrade(s.maxIncline)} today. Let the legs loosen.",
                drill = "${fmtGrade(s.maxIncline)} climbed. Shake the legs out.",
                data = "Peak incline ${fmtGrade(s.maxIncline)}, average ${fmtSpeed(s.avgSpeed)}.",
                zen = "The ${fmtGrade(s.maxIncline)} climb is behind you. Let the legs soften.",
            )
            else -> voiceLine(
                supportive = "Halfway through the cool-down. Shoulders loose, easy steps.",
                drill = "Halfway down. Stay tall.",
                data = "Cool-down half done. ${fmtDistExact(s.distance)} so far.",
                zen = "Halfway. Let each breath get longer.",
            )
        }
        return Moment("cooldown_mid", line, "halfway through the cool-down", priority = 2)
    }

    private fun buildCoolEnd(): Moment = Moment(
        "cooldown_end",
        voiceLine(
            supportive = "Nearly there. The belt is about to stop.",
            drill = "Belt stops in a moment. Stay on your feet.",
            data = "Cool-down ending. Belt stopping shortly.",
            zen = "The belt is about to come to rest.",
        ),
        "the belt is about to stop", priority = 3,
    )

    // -------------------------------------------------------------------------
    // Rate limiting & bookkeeping
    // -------------------------------------------------------------------------

    private fun allowed(kind: String, now: Long): Boolean {
        // Opening, cooldown, summary, and resumed are lifecycle moments — always allowed.
        if (kind == "opening" || kind == "summary" || kind.startsWith("cooldown") || kind == "resumed") {
            return true
        }

        val gapScale = when (config.talk) {
            TALK_SPARING -> 2.0
            TALK_CHATTY -> 0.7
            else -> 1.0
        }
        val floor = when (kind) {
            "segment" -> (SEGMENT_GAP_MS * if (config.talk == TALK_SPARING) 1.3 else 1.0).toLong()
            // Hill conquest naturally lands ~35s after the crest lookahead; HR recovery ~45s after conquest.
            "hill_conquered" -> 30_000L
            "hr_recovery" -> 40_000L
            // Halfway is a once-per-run landmark; let it breathe 45s after a terrain cue.
            "halfway" -> 45_000L
            else -> (MIN_GAP_MS * gapScale).toLong()
        }

        if (lastSpokeAt > 0L && now - lastSpokeAt < floor) return false

        val perKindGap = when (kind) {
            "pace_drop" -> DROP_GAP_MS
            "zone_low", "zone_high" -> ZONE_GAP_MS
            "cardiac_drift" -> DRIFT_GAP_MS
            "hr_recovery" -> 6 * 60_000L
            "hill_conquered" -> 3 * 60_000L
            "form" -> FORM_GAP_MS
            else -> 0L
        }
        val last = kindLastAt[kind] ?: return true
        return now - last >= (perKindGap * gapScale).toLong()
    }

    @Synchronized
    private fun recordSpoken(m: Moment, now: Long) {
        if (m.kind != "summary") {
            lastSpokeAt = now
            if (m.kind == "segment") lastSegmentSpokeAt = now
        }
        kindLastAt[m.kind] = now
        kindCount[m.kind] = (kindCount[m.kind] ?: 0) + 1
        awaitingSince = now
        awaitingKind = m.kind
        said.addLast(m.line)
        while (said.size > 6) said.removeFirst()
    }

    // -------------------------------------------------------------------------
    // Helpers
    // -------------------------------------------------------------------------

    private fun isCooldownSegment(s: Snapshot): Boolean {
        if (s.session == Session.COOLDOWN) return true
        if (s.segments <= 0 || s.segment != s.segments) return false
        if (s.segmentLabel.contains("cool", ignoreCase = true) ||
            s.segmentLabel.contains("wind", ignoreCase = true)
        ) return true
        return s.incline <= 0.1 && s.suggestPace > 0.0 && s.avgSpeed > 0.0 &&
            s.suggestPace < s.avgSpeed - 0.5
    }

    private fun isRunning(s: Snapshot): Boolean =
        s.speed >= RUN_SPEED_KPH || s.avgSpeed >= RUN_SPEED_KPH

    private fun zoneOf(share: Double): Int = when {
        share < Z1_TOP -> 1
        share < Z2_TOP -> 2
        share < Z3_TOP -> 3
        share < Z4_TOP -> 4
        else -> 5
    }

    private fun voiceLine(
        supportive: String,
        drill: String,
        data: String,
        zen: String,
    ): String = when (config.voice) {
        VOICE_DRILL -> drill
        VOICE_DATA -> data
        VOICE_ZEN -> zen
        else -> supportive
    }

    private fun unitMeters(): Double = if (config.imperial) M_PER_MILE else M_PER_KM
    private fun unitShort(): String = if (config.imperial) "mi" else "km"
    private fun speedUnit(): String = if (config.imperial) "mph" else "km/h"

    private fun fmtSpeed(kph: Double): String {
        val v = if (config.imperial) kph * KPH_TO_MPH else kph
        return "${"%.1f".fmt(v)} ${speedUnit()}"
    }

    private fun fmtSpeedDelta(deltaKph: Double): String {
        val v = if (config.imperial) deltaKph * KPH_TO_MPH else deltaKph
        return "${"%.1f".fmt(v)} ${speedUnit()}"
    }

    private fun fmtDistShort(meters: Double): String {
        val u = meters / unitMeters()
        return "${"%.1f".fmt(u)} ${unitShort()}"
    }

    private fun fmtDistExact(meters: Double): String {
        val u = meters / unitMeters()
        return "${"%.2f".fmt(u)} ${unitShort()}"
    }

    private fun fmtWholeUnit(n: Int): String = "$n ${unitShort()}"

    private fun fmtDistDelta(meters: Double): String {
        return if (config.imperial) {
            val mi = meters / M_PER_MILE
            if (mi < 0.2) "${(meters * 1.09361).roundToInt()} yd" else "${"%.2f".fmt(mi)} mi"
        } else {
            if (meters < 1000.0) "${meters.roundToInt()} m" else "${"%.2f".fmt(meters / 1000.0)} km"
        }
    }

    private fun fmtPace(secPerUnit: Double): String {
        val total = secPerUnit.roundToInt().coerceAtLeast(1)
        val m = total / 60
        val sec = total % 60
        return "%d:%02d/%s".fmt(m, sec, unitShort())
    }

    private fun fmtClock(sec: Double): String {
        val total = sec.roundToInt().coerceAtLeast(0)
        val m = total / 60
        val s = total % 60
        return "%d:%02d".fmt(m, s)
    }

    private fun fmtGrade(v: Double): String = "${"%.1f".fmt(v).removeSuffix(".0")}%"

    private fun fmtDuration(sec: Double): String {
        val s = sec.roundToInt().coerceAtLeast(0)
        return when {
            s < 75 -> "${((s + 2) / 5) * 5} s"
            s < 105 -> "90 s"
            s < 360 -> {
                val halves = (s / 30.0).roundToInt()
                if (halves % 2 == 0) "${halves / 2} min" else "${halves / 2}½ min"
            }
            else -> "${(s / 60.0).roundToInt()} min"
        }
    }

    private fun formatNextDuration(s: Snapshot): String {
        if (s.nextDuration <= 0.0) return ""
        return if (s.segmentLeftIsDistance) {
            fmtDistDelta(s.nextDuration)
        } else {
            fmtDuration(s.nextDuration)
        }
    }

    private fun hrSuffix(s: Snapshot): String =
        if (s.pulse > 0) ", ${s.pulse} bpm" else ""

    private fun hrAvgSuffix(s: Snapshot): String =
        if (s.avgPulse > 0) ", avg ${s.avgPulse} bpm" else ""

    private fun round1(v: Double): Double = (v * 10.0).roundToInt() / 10.0

    /**
     * Convert a concise HUD ribbon line into natural spoken English for TTS
     * engines like Piper, which otherwise read abbreviations literally
     * ("8.4 km/h" -> "eight point four k m slash h", "15 s" -> "fifteen ess").
     */
    fun toSpoken(line: String): String {
        var t = line
        fun cleanNum(num: String): String = num.removeSuffix(".0").removeSuffix(".00")

        // Em-dash and parentheses -> natural pauses
        t = t.replace(" — ", ", ")
        t = t.replace("—", ", ")
        t = t.replace(" (", ", ")
        t = t.replace("(", "")
        t = t.replace(")", "")

        // Data Nerd summary slash: "3.91 km / 29 min" -> "3.91 km in 29 min"
        t = Regex("""(\d+(?:\.\d+)?\s*(?:km|mi))\s*/\s*(\d+\s*min)""")
            .replace(t) { "${it.groupValues[1]} in ${it.groupValues[2]}" }

        // Split paces: "7:30/km" -> "7 30 per kilometre", "7:00/km" -> "7 minutes per kilometre"
        t = Regex("""(\d+):(\d{2})/(km|mi)\b""").replace(t) { m ->
            val mins = m.groupValues[1]
            val secs = m.groupValues[2]
            val unit = if (m.groupValues[3] == "mi") "mile" else "kilometre"
            when {
                secs == "00" -> "$mins minutes per $unit"
                secs.startsWith("0") -> "$mins oh ${secs[1]} per $unit"
                else -> "$mins $secs per $unit"
            }
        }

        // Split deltas: "22s/km" or "-14s"
        t = Regex("""(\d+)\s*s/(km|mi)\b""").replace(t) { m ->
            val n = m.groupValues[1]
            val unit = if (m.groupValues[2] == "mi") "mile" else "kilometre"
            val secWord = if (n == "1") "second" else "seconds"
            "$n $secWord per $unit"
        }

        // Half-minutes: "2½ min" -> "2 and a half minutes"
        t = Regex("""(\d+)½\s*min\b""").replace(t) { "${it.groupValues[1]} and a half minutes" }
        t = t.replace("½", " and a half")

        // Speeds: "8.4 km/h" -> "8.4 kilometres an hour", "8.0 km/h" -> "8 kilometres an hour"
        t = Regex("""(\d+(?:\.\d+)?)\s*km/h\b""").replace(t) {
            "${cleanNum(it.groupValues[1])} kilometres an hour"
        }
        t = Regex("""(\d+(?:\.\d+)?)\s*mph\b""").replace(t) {
            "${cleanNum(it.groupValues[1])} miles an hour"
        }

        // Distances: km, mi, m, yd
        t = Regex("""(\d+(?:\.\d+)?)\s*km\b""").replace(t) {
            val n = cleanNum(it.groupValues[1])
            "$n ${if (n == "1") "kilometre" else "kilometres"}"
        }
        t = Regex("""(\d+(?:\.\d+)?)\s*mi\b""").replace(t) {
            val n = cleanNum(it.groupValues[1])
            "$n ${if (n == "1") "mile" else "miles"}"
        }
        t = Regex("""(\d+)\s*m\b""").replace(t) {
            val n = it.groupValues[1]
            "$n ${if (n == "1") "metre" else "metres"}"
        }
        t = Regex("""(\d+)\s*yd\b""").replace(t) {
            val n = it.groupValues[1]
            "$n ${if (n == "1") "yard" else "yards"}"
        }

        // Durations: s, min (both "15 s", "11s", and "1-min")
        t = Regex("""\b(\d+)-min\b""").replace(t) { "${it.groupValues[1]}-minute" }
        t = Regex("""\b(\d+)\s*s\b""").replace(t) {
            val n = it.groupValues[1]
            "$n ${if (n == "1") "second" else "seconds"}"
        }
        t = Regex("""\b(\d+)\s*min\b""").replace(t) {
            val n = it.groupValues[1]
            "$n ${if (n == "1") "minute" else "minutes"}"
        }

        // Signed/unsigned grades: "-1%" -> "minus 1 percent", "6.5%" -> "6.5 percent"
        t = Regex("""-(\d+(?:\.\d+)?)%""").replace(t) {
            "minus ${cleanNum(it.groupValues[1])} percent"
        }
        t = Regex("""(\d+(?:\.\d+)?)%""").replace(t) {
            "${cleanNum(it.groupValues[1])} percent"
        }

        // Heart rate, signs, abbreviations
        t = Regex("""±(\d+)""").replace(t) { "within ${it.groupValues[1]}" }
        t = Regex("""\+(\d+)""").replace(t) { "plus ${it.groupValues[1]}" }
        t = Regex("""(?<!\w)-(\d+)\s*(beats|bpm|second|seconds)""").replace(t) {
            "down ${it.groupValues[1]} ${it.groupValues[2]}"
        }
        t = Regex("""\bbpm\b""").replace(t, "beats per minute")
        t = Regex("""\bHRR\b""").replace(t, "heart rate recovery")
        t = Regex("""\bHR's\b""").replace(t, "heart rate has")
        t = Regex("""\bHR\b""").replace(t, "heart rate")
        t = Regex("""\best\.\s*""").replace(t, "estimated ")
        t = Regex("""\bavg\b""").replace(t, "average")
        t = Regex("""\bvs\s+prev\b""").replace(t, "versus previous")
        t = Regex("""\bvs\b""").replace(t, "versus")

        // Clean any double spaces or awkward punctuation from substitutions
        t = Regex("""\s{2,}""").replace(t, " ").replace(" ,", ",").replace(" .", ".").trim()
        return t
    }
}
