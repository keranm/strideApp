package dev.stride.hud

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Unit tests and realistic full-workout simulations for the local-first [Coach].
 *
 * Uses an injected virtual clock so a 45-minute run executes in milliseconds
 * and every coaching line can be inspected and verified deterministically.
 */
class CoachTest {

    private data class Spoken(val elapsedSec: Int, val kind: String, val line: String)

    /** Simulate a template plan at 1 Hz (or 2 Hz) and return every spoken line. */
    private fun simulatePlan(
        templateId: String,
        minutes: Int,
        config: Coach.Config = Coach.Config(),
        baseline: Coach.Baseline = Coach.Baseline(),
        hrMax: Int = 170,
        speedFn: (elapsedSec: Double, step: Plan.Step, stepIdx: Int, totalSteps: Int) -> Double,
        pulseFn: (elapsedSec: Double, step: Plan.Step, speed: Double) -> Int,
    ): Pair<List<Spoken>, String> {
        var nowMs = 10_000L
        val coach = Coach { nowMs }
        coach.config = config
        coach.baseline = baseline

        val tpl = Plan.byId(templateId)!!
        val steps = Plan.resolve(tpl, minutes, -3.0, 12.0)
        val totalSec = steps.last().endSec
        val peakIncline = steps.maxOf { it.incline }

        val out = ArrayList<Spoken>()
        var distance = 0.0
        var calories = 0.0
        var maxSpeed = 0.0
        var maxIncline = 0.0
        var pulseSum = 0L
        var pulseSamples = 0
        var maxPulse = 0
        var lastSummary = ""

        // Start from WELCOME so reset() runs just like on the console.
        coach.observe(baseSnap(session = Session.WELCOME))

        val totalSteps = minutes * 60
        for (sec in 0..totalSteps) {
            nowMs += 1_000L
            val elapsed = sec.toDouble()
            val idx = steps.indexOfLast { elapsed >= it.startSec }.coerceIn(0, steps.lastIndex)
            val step = steps[idx]
            val next = steps.getOrNull(idx + 1)
            val remainingSteep = if (idx + 1 < steps.size) {
                steps.subList(idx + 1, steps.size).count { it.incline >= Coach.STEEP_GRADE }
            } else 0

            val speed = speedFn(elapsed, step, idx, steps.size)
            val incline = step.incline
            val pulse = pulseFn(elapsed, step, speed)

            if (sec > 0) {
                distance += speed / 3.6
                calories += (speed * 0.16 + incline.coerceAtLeast(0.0) * 0.03)
            }
            if (speed > maxSpeed) maxSpeed = speed
            if (incline > maxIncline) maxIncline = incline
            if (pulse > 0) {
                pulseSum += pulse
                pulseSamples++
                if (pulse > maxPulse) maxPulse = pulse
            }

            val avgSpeed = if (elapsed > 0) distance / elapsed * 3.6 else speed
            val avgPulse = if (pulseSamples > 0) (pulseSum / pulseSamples).toInt() else 0

            val snap = baseSnap(
                session = Session.ACTIVE,
                speed = speed,
                incline = incline,
                targetSpeed = speed,
                targetIncline = incline,
                distance = distance,
                elapsed = elapsed,
                calories = calories,
                pulse = pulse,
                avgSpeed = avgSpeed,
                maxSpeed = maxSpeed,
                maxIncline = maxIncline,
                avgPulse = avgPulse,
                maxPulse = maxPulse,
                hrMax = hrMax,
                who = "Keran",
                plan = tpl.name,
                segment = idx + 1,
                segments = steps.size,
                segmentLabel = step.label,
                segmentLeft = (step.endSec - elapsed).coerceAtLeast(0.0),
                nextLabel = next?.label ?: "",
                nextIncline = next?.incline ?: 0.0,
                nextDuration = next?.seconds ?: 0.0,
                remainingSteepClimbs = remainingSteep,
                planTotalSec = totalSec,
                planPeakIncline = peakIncline,
                planElapsed = elapsed,
                suggestPace = 8.0 + step.paceDelta,
            )

            coach.observe(snap)?.let { m ->
                out.add(Spoken(sec, m.kind, m.line))
                if (m.kind == "summary") lastSummary = m.line
            }
        }
        return Pair(out, lastSummary)
    }

    private fun baseSnap(
        session: Int = Session.ACTIVE,
        speed: Double = 0.0,
        incline: Double = 0.0,
        targetSpeed: Double = speed,
        targetIncline: Double = incline,
        distance: Double = 0.0,
        elapsed: Double = 0.0,
        calories: Double = 0.0,
        pulse: Int = 0,
        avgSpeed: Double = speed,
        maxSpeed: Double = speed,
        maxIncline: Double = incline,
        avgPulse: Int = pulse,
        maxPulse: Int = pulse,
        hrMax: Int = 170,
        who: String = "Keran",
        plan: String = "",
        segment: Int = 0,
        segments: Int = 0,
        segmentLabel: String = "",
        segmentLeft: Double = 0.0,
        nextLabel: String = "",
        nextIncline: Double = 0.0,
        nextDuration: Double = 0.0,
        remainingSteepClimbs: Int = 0,
        planTotalSec: Double = 0.0,
        planPeakIncline: Double = 0.0,
        planElapsed: Double = elapsed,
        suggestPace: Double = 0.0,
        ramping: String = "",
        phaseLeft: Double = 0.0,
        phaseTotal: Double = 0.0,
    ) = Snapshot(
        speed = speed,
        incline = incline,
        targetSpeed = targetSpeed,
        targetIncline = targetIncline,
        distance = distance,
        elapsed = elapsed,
        calories = calories,
        pulse = pulse,
        fan = 0,
        session = session,
        workout = "workout",
        dmk = false,
        ramping = ramping,
        phaseLeft = phaseLeft,
        phaseTotal = phaseTotal,
        boardMode = 2,
        avgSpeed = avgSpeed,
        maxSpeed = maxSpeed,
        avgIncline = incline,
        maxIncline = maxIncline,
        avgPulse = avgPulse,
        maxPulse = maxPulse,
        hrMax = hrMax,
        who = who,
        plan = plan,
        segment = segment,
        segments = segments,
        segmentLabel = segmentLabel,
        segmentLeft = segmentLeft,
        nextLabel = nextLabel,
        nextIncline = nextIncline,
        nextDuration = nextDuration,
        remainingSteepClimbs = remainingSteepClimbs,
        planTotalSec = planTotalSec,
        planPeakIncline = planPeakIncline,
        planElapsed = planElapsed,
        suggestPace = suggestPace,
    )

    private fun printTranscript(title: String, lines: List<Spoken>) {
        println("\n========== $title (${lines.size} lines) ==========")
        for (s in lines) {
            val m = s.elapsedSec / 60
            val sec = s.elapsedSec % 60
            println("  [%02d:%02d] %-14s | %s".format(m, sec, s.kind, s.line))
        }
    }

    @Test
    fun steady45MinSimulation_matchesRealRunAndEliminatesNoise() {
        // Prior 45-min Steady from history.json (5729 m, 7.6 avg, 145 avg HR)
        val prevWalk = History.Walk(
            who = "Keran", startedAt = 1_797_476_296_996L,
            elapsed = 2700.0, distance = 5729.0, calories = 582.0, climbM = 120.0,
            avgSpeed = 7.6, maxSpeed = 8.0, maxIncline = 5.0,
            avgPulse = 145, maxPulse = 167, plan = "Steady",
        )
        val baseline = Coach.Baseline.from(
            walks = listOf(prevWalk), plan = "Steady",
            planTotalSec = 2700.0, nowEpochMs = 1_797_562_696_996L,
        )

        val (lines, summary) = simulatePlan(
            templateId = "steady",
            minutes = 45,
            config = Coach.Config(talk = Coach.TALK_NORMAL, voice = Coach.VOICE_SUPPORTIVE),
            baseline = baseline,
            hrMax = 170,
            speedFn = { elapsed, step, _, _ ->
                when {
                    elapsed < 60 -> 6.5
                    step.label == "Cool down" -> 6.0
                    elapsed > 1800 -> 8.2 // strong negative-split finish!
                    else -> 8.0
                }
            },
            pulseFn = { elapsed, step, _ ->
                when {
                    elapsed < 120 -> 115 + (elapsed / 6).toInt()
                    step.incline >= 5.0 -> 163
                    step.label == "Back to steady" && elapsed - step.startSec < 40 -> 158
                    step.label == "Back to steady" -> 148
                    step.label == "Cool down" -> 134
                    else -> 142 + (step.incline * 2.5).toInt()
                }
            },
        )

        printTranscript("45-MIN STEADY (Supportive, Normal)", lines)

        val kinds = lines.map { it.kind }
        assertTrue("Expected opening briefing", "opening" in kinds)
        assertTrue("Expected terrain lookaheads", "segment" in kinds)
        assertTrue("Expected halfway callout", "halfway" in kinds)
        assertTrue("Expected hill_conquered after 5% climb", "hill_conquered" in kinds)
        assertTrue("Expected hr_recovery after 5% climb", "hr_recovery" in kinds)
        assertTrue("Expected summary line", summary.isNotEmpty())

        // Regression assertions against v1's worst annoyances:
        assertFalse("Must never emit 'steady' spam", "steady" in kinds)
        assertFalse("Must never emit empty 'checkin' filler", "checkin" in kinds)
        assertFalse("Must never nag pace_drop during Cool down", "pace_drop" in kinds)
        assertFalse("Must not nag runner zone_high at 158-163 on a hill", "zone_high" in kinds)

        // Segment lookaheads must include duration ("min" or "s")
        val segLines = lines.filter { it.kind == "segment" }
        assertTrue("Lookaheads should mention duration", segLines.all { it.line.contains("min") || it.line.contains(" s") })
        // Reasonable total volume for a 45-min guided run (not silent, not chatty spam)
        assertTrue("Expected 9..17 crisp lines in 45 min, got ${lines.size}", lines.size in 9..17)
    }

    @Test
    fun rollingHills30MinSimulation_handlesSteepWallAndDownhills() {
        val (lines, summary) = simulatePlan(
            templateId = "rolling",
            minutes = 30,
            config = Coach.Config(talk = Coach.TALK_NORMAL, voice = Coach.VOICE_DATA),
            hrMax = 170,
            speedFn = { elapsed, step, _, _ ->
                when {
                    elapsed < 45 -> 6.5
                    step.label == "Cool down" -> 5.8
                    step.incline >= 9.0 -> 7.8
                    step.incline < 0.0 -> 9.2
                    else -> 8.2
                }
            },
            pulseFn = { elapsed, step, _ ->
                when {
                    elapsed < 90 -> 120
                    step.incline >= 9.0 -> 172
                    step.incline >= 6.0 -> 162
                    step.incline < 0.0 -> 144
                    step.label == "Cool down" -> 132
                    else -> 148
                }
            },
        )

        printTranscript("30-MIN ROLLING HILLS (Data Nerd, Normal)", lines)

        val kinds = lines.map { it.kind }
        assertTrue("Expected opening", "opening" in kinds)
        assertTrue("Expected steep wall lookahead", lines.any { it.kind == "segment" && it.line.contains("9.5%") })
        assertTrue("Expected hill_conquered", "hill_conquered" in kinds)
        assertTrue("Expected summary", summary.isNotEmpty())
        assertFalse("Must never nag pace_drop during Cool down or climbs", "pace_drop" in kinds)
    }

    @Test
    fun cardiacDrift_firesWhenHrCreepsUpAtConstantSpeedAndGrade() {
        var nowMs = 10_000L
        val coach = Coach { nowMs }
        coach.config = Coach.Config(talk = Coach.TALK_NORMAL, milestones = false)
        coach.observe(baseSnap(session = Session.WELCOME))

        var driftLine = ""
        var driftCount = 0
        var dist = 0.0
        for (sec in 0..1600) {
            nowMs += 1_000L
            dist += 8.0 / 3.6
            // Constant 8.0 km/h at 1.0% grade, HR drifts from 136 bpm to 153 bpm over 20 min
            val hr = (136 + (sec / 70.0).toInt()).coerceAtMost(155)
            val snap = baseSnap(
                session = Session.ACTIVE,
                speed = 8.0,
                incline = 1.0,
                distance = dist,
                elapsed = sec.toDouble(),
                pulse = hr,
                avgSpeed = 8.0,
                avgPulse = (136 + hr) / 2,
                hrMax = 175,
            )
            coach.observe(snap)?.let { m ->
                if (m.kind == "cardiac_drift") {
                    driftCount++
                    driftLine = m.line
                }
            }
        }
        println("\n[Cardiac Drift Test] fired=$driftCount -> \"$driftLine\"")
        assertEquals("Cardiac drift should fire once, not spam", 1, driftCount)
        assertTrue("Drift line should mention bpm", driftLine.contains("bpm"))
    }

    @Test
    fun cardiacDrift_staysQuietOnceTheBeltHasBeenTurnedDown() {
        var nowMs = 10_000L
        val coach = Coach { nowMs }
        coach.config = Coach.Config(talk = Coach.TALK_NORMAL, milestones = false)
        coach.observe(baseSnap(session = Session.WELCOME))
        var dist = 0.0
        val kinds = mutableListOf<String>()
        for (sec in 0..2000) {
            nowMs += 1_000L
            // The rise is real at 10 km/h, but the belt drops to 8 before it can be said.
            val speed = if (sec < 1727) 10.0 else 8.0
            val hr = if (sec < 1620) 128 else 139
            dist += speed / 3.6
            coach.observe(baseSnap(
                session = Session.ACTIVE, speed = speed, incline = 0.0, distance = dist,
                elapsed = sec.toDouble(), pulse = hr, avgSpeed = 9.7, avgPulse = 130, hrMax = 175,
            ))?.let { kinds += it.kind }
        }
        assertFalse("The pace has changed, so it is not the same pace", "cardiac_drift" in kinds)
    }

    @Test
    fun settings_enabledSparingMilestonesImperialAndVoicesWork() {
        // 1. Disabled coach stays completely silent.
        val (silent, silentSum) = simulatePlan(
            templateId = "steady", minutes = 30,
            config = Coach.Config(enabled = false),
            speedFn = { _, _, _, _ -> 7.5 },
            pulseFn = { _, _, _ -> 140 },
        )
        assertTrue("Disabled coach must emit nothing", silent.isEmpty())
        assertEquals("", silentSum)

        // 2. Sparing mode speaks much less than normal and skips physiological advisories.
        val (sparing, _) = simulatePlan(
            templateId = "steady", minutes = 45,
            config = Coach.Config(talk = Coach.TALK_SPARING),
            speedFn = { _, step, _, _ -> if (step.label == "Cool down") 6.0 else 8.0 },
            pulseFn = { _, step, _ -> if (step.incline >= 5.0) 162 else 144 },
        )
        printTranscript("45-MIN STEADY (Supportive, SPARING)", sparing)
        assertTrue("Sparing should stay concise (<= 11 lines), got ${sparing.size}", sparing.size <= 11)
        assertFalse("Sparing should skip hr_recovery", sparing.any { it.kind == "hr_recovery" })

        // 3. Imperial mode formats in mph and mi.
        val (imperial, impSum) = simulatePlan(
            templateId = "steady", minutes = 30,
            config = Coach.Config(imperial = true, voice = Coach.VOICE_DRILL),
            speedFn = { _, step, _, _ -> if (step.label == "Cool down") 5.5 else 8.0 },
            pulseFn = { _, _, _ -> 142 },
        )
        printTranscript("30-MIN STEADY (Drill Sergeant, IMPERIAL)", imperial)
        assertTrue("Imperial summary should use mi", impSum.contains("mi"))
        assertFalse("Imperial lines should not leak km/h", imperial.any { it.line.contains("km/h") })

        // 4. Milestones toggle off suppresses milestone events.
        val (noMiles, _) = simulatePlan(
            templateId = "steady", minutes = 30,
            config = Coach.Config(milestones = false),
            speedFn = { _, _, _, _ -> 8.0 },
            pulseFn = { _, _, _ -> 142 },
        )
        assertFalse("Milestones=false must emit no milestone moments", noMiles.any { it.kind == "milestone" })
    }

    @Test
    fun walkingZoneGuidance_nudgesEasyWalkerAndProtectsFlatOverexertion() {
        var nowMs = 10_000L
        val coach = Coach { nowMs }
        coach.config = Coach.Config(talk = Coach.TALK_NORMAL, milestones = false)
        coach.observe(baseSnap(session = Session.WELCOME))

        val kinds = ArrayList<String>()
        var dist = 0.0
        for (sec in 0..900) {
            nowMs += 1_000L
            // Easy walk at 4.5 km/h with very low HR (90 bpm vs 170 max = 53% < 58%)
            val speed = 4.5
            dist += speed / 3.6
            val hr = if (sec < 500) 90 else 150 // then spikes to 88% on flat ground
            val snap = baseSnap(
                session = Session.ACTIVE,
                speed = speed,
                incline = 0.0,
                distance = dist,
                elapsed = sec.toDouble(),
                pulse = hr,
                avgSpeed = speed,
                avgPulse = hr,
                hrMax = 170,
            )
            coach.observe(snap)?.let { m ->
                kinds.add(m.kind)
                println("  [Walk Zone %02d:%02d] %-10s | %s".format(sec / 60, sec % 60, m.kind, m.line))
            }
        }
        assertTrue("Easy walker at 53% max HR should get zone_low", "zone_low" in kinds)
        assertTrue("Walker at 88% max HR on flat ground should get zone_high", "zone_high" in kinds)
    }

    @Test
    fun freeRunClosingLine_handlesShortAndFullSessions() {
        val coach = Coach { 10_000L }
        val shortSnap = baseSnap(elapsed = 120.0, distance = 250.0, avgSpeed = 7.5)
        assertEquals("Too-short run gets no closing line", "", coach.closingLine(shortSnap))

        val fullSnap = baseSnap(elapsed = 1500.0, distance = 3300.0, avgSpeed = 7.9, avgPulse = 148)
        val line = coach.closingLine(fullSnap)
        assertTrue("25-min free run should get a closing line", line.contains("3.30 km"))
        assertTrue("Closing line should mention avg HR", line.contains("148 bpm"))
    }

    @Test
    fun voiceLeadSec_firesLookaheadEarlyAndAdjustsStatedCountdown() {
        var nowMs = 10_000L
        val coach = Coach { nowMs }
        coach.config = Coach.Config(voiceLeadSec = 3.0, milestones = false)
        coach.observe(baseSnap(session = Session.WELCOME))

        // First frame opens the plan briefing.
        coach.observe(
            baseSnap(
                session = Session.ACTIVE,
                speed = 8.0,
                incline = 0.0,
                elapsed = 5.0,
                plan = "Steady",
                segment = 1,
                segments = 7,
                segmentLabel = "Settle in",
                segmentLeft = 300.0,
                nextLabel = "Gentle rise",
                nextIncline = 2.0,
                nextDuration = 300.0,
                planTotalSec = 2700.0,
            )
        )

        // Advance well past opening cooldown; at 18 s left (15 s + 3 s voice lead),
        // the lookahead should fire early while saying "in 15 s" for when TTS lands.
        nowMs += 120_000L
        val moment = coach.observe(
            baseSnap(
                session = Session.ACTIVE,
                speed = 8.0,
                incline = 0.0,
                targetIncline = 0.0,
                elapsed = 360.0,
                plan = "Steady",
                segment = 1,
                segments = 7,
                segmentLabel = "Settle in",
                segmentLeft = 18.0,
                nextLabel = "Gentle rise",
                nextIncline = 2.0,
                nextDuration = 300.0,
                planTotalSec = 2700.0,
            )
        )
        assertTrue("Expected segment lookahead at 18s with 3s voice lead", moment != null && moment.kind == "segment")
        assertTrue("Line should state adjusted 'in 15 s', got: ${moment?.line}", moment!!.line.contains("in 15 s"))
    }

    @Test
    fun toSpoken_expandsUnitsAbbreviationsAndFractionsForTts() {
        val coach = Coach { 0L }

        val cases = listOf(
            "Held 8.4 km/h right over that 6.5% climb — strong." to
                "Held 8.4 kilometres an hour right over that 6.5 percent climb, strong.",
            "6.5% climb in 15 s for 3½ min. Settle your breathing early." to
                "6.5 percent climb in 15 seconds for 3 and a half minutes. Settle your breathing early.",
            "Drops downhill to -1% in 15 s for 2 min — shake the legs loose." to
                "Drops downhill to minus 1 percent in 15 seconds for 2 minutes, shake the legs loose.",
            "9.5% climb in 15 s — only 90 s. Shorten the stride and stay tall." to
                "9.5 percent climb in 15 seconds, only 90 seconds. Shorten the stride and stay tall.",
            "Halfway — 1.99 km down, on pace for 3.9 km (129 m behind last time)." to
                "Halfway, 1.99 kilometres down, on pace for 3.9 kilometres, 129 metres behind last time.",
            "2 km — 7:30/km split, 11s faster than the last. Negative split working." to
                "2 kilometres, 7 30 per kilometre split, 11 seconds faster than the last. Negative split working.",
            "1-min moving HRR: -14 bpm (now 148 bpm)." to
                "1-minute moving heart rate recovery: down 14 beats per minute, now 148 beats per minute.",
            "2.34 mi in 29 min — averaged 5.0 mph at 142 bpm." to
                "2.34 miles in 29 minutes, averaged 5 miles an hour at 142 beats per minute.",
            "5.70 km in 44 min on Steady — finished 22s/km faster than you started." to
                "5.70 kilometres in 44 minutes on Steady, finished 22 seconds per kilometre faster than you started.",
        )

        for ((raw, expected) in cases) {
            val actual = coach.toSpoken(raw)
            println("  [TTS] $raw\n     -> $actual")
            assertEquals("Mismatch for: $raw", expected, actual)
        }
    }

    /** Ten minutes at 9 km/h, then a cool-down. Returns the coach and what the cool-down said. */
    private fun coolDown(minutes: Int, talk: String, pulseAt: (Int) -> Int) = coolDownFor(minutes * 60, talk, pulseAt)

    private fun coolDownFor(total: Int, talk: String, pulseAt: (Int) -> Int): Pair<Coach, List<Spoken>> {
        var nowMs = 10_000L
        val coach = Coach { nowMs }
        coach.config = Coach.Config(talk = talk)
        coach.observe(baseSnap(session = Session.WELCOME))
        for (sec in 0..600) {
            nowMs += 1_000L
            coach.observe(baseSnap(speed = 9.0, distance = sec * 2.5, elapsed = sec.toDouble(), pulse = pulseAt(0)))
        }
        val out = ArrayList<Spoken>()
        for (sec in 0..total) {
            nowMs += 1_000L
            coach.observe(baseSnap(
                session = Session.COOLDOWN, speed = 5.0, distance = 1500.0 + sec * 1.4,
                elapsed = 600.0 + sec, pulse = pulseAt(sec),
                phaseLeft = (total - sec).toDouble(), phaseTotal = total.toDouble(),
            ))?.let { out.add(Spoken(sec, it.kind, it.line)) }
        }
        return Pair(coach, out)
    }

    @Test
    fun `a cool-down opens, reflects, sums up and warns before stopping`() {
        for (min in Settings.COOLDOWN_CHOICES) {
            val said = coolDown(min, Coach.TALK_NORMAL) { if (it == 0) 150 else 150 - it / 3 }.second
            assertEquals(listOf("cooldown", "cooldown_mid", "summary", "cooldown_end"), said.map { it.kind })
            assertTrue(said[1].line, said[1].line.contains("bpm"))
            assertTrue("the warning comes before the stop", said[3].elapsedSec < min * 60)
        }
    }

    @Test
    fun `the end of a last recovery sums up without talking over itself`() {
        val said = coolDownFor(30, Coach.TALK_NORMAL) { 120 }.second
        assertEquals(listOf("summary", "cooldown_end"), said.map { it.kind })
        assertTrue(said[1].elapsedSec - said[0].elapsedSec >= 10)
    }

    @Test
    fun `without a strap the midway line uses something else`() {
        val mid = coolDown(2, Coach.TALK_NORMAL) { 0 }.second.first { it.kind == "cooldown_mid" }
        assertFalse(mid.line, mid.line.contains("bpm"))
    }

    @Test
    fun `sparing keeps the essentials`() {
        val kinds = coolDown(2, Coach.TALK_SPARING) { 0 }.second.map { it.kind }
        assertFalse("cooldown_mid" in kinds)
        assertTrue("cooldown_end" in kinds)
    }

    @Test
    fun `going back to the workout lets a second cool-down speak`() {
        val coach = coolDown(2, Coach.TALK_NORMAL) { 0 }.first
        for (back in listOf(Session.ACTIVE, Session.WARMUP)) {
            coach.observe(baseSnap(session = back, speed = 9.0, elapsed = 800.0))
            val again = coach.observe(baseSnap(session = Session.COOLDOWN, speed = 9.0, elapsed = 801.0,
                phaseLeft = 120.0, phaseTotal = 120.0))
            assertEquals("cooldown", again?.kind)
        }
    }
}
