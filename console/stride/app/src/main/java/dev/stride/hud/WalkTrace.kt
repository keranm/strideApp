package dev.stride.hud

import android.content.Context
import android.util.Log
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.util.UUID

/**
 * Each walk second by second, kept until the walker's phone has it.
 *
 * [History] keeps a summary of every walk forever and deliberately no trace.
 * This is the other half: one row a second while the belt runs, plus pauses
 * and plan segments, written when the walk ends and deleted once Stride
 * Companion says it has saved it (see PhoneLink). Nothing is written while the link is off.
 * Only the newest [KEEP] are held, so a phone that never comes back can't
 * fill the disk.
 *
 * Fed from the poll loop ([tick]) and finished from the bridge thread
 * ([finish]), hence the locking.
 */
class WalkTrace(context: Context) {

    private val dir = File(context.filesDir, "traces").apply { mkdirs() }

    // --- recording ---------------------------------------------------------------

    private var id = ""
    private var startUptime = 0L
    private var lastSession = -1
    private var lastLabel = ""
    private var lastRowSec = -1L
    private val rows = ArrayList<DoubleArray>()
    private val events = JSONArray()

    /** A new session: called with the same uptime instant MainActivity times it from. */
    @Synchronized
    fun begin(startUptimeMs: Long) {
        id = UUID.randomUUID().toString()
        startUptime = startUptimeMs
        lastSession = -1
        lastLabel = ""
        lastRowSec = -1L
        rows.clear()
        while (events.length() > 0) events.remove(0)
    }

    /** Every poll. Keeps one row per second while the belt is live. */
    @Synchronized
    fun tick(s: Snapshot, nowUptimeMs: Long) {
        if (startUptime == 0L) return
        val tS = (nowUptimeMs - startUptime) / 1000.0
        val moving = Session.isMoving(s.session)
        if (s.session == Session.PAUSED && Session.isMoving(lastSession)) event(tS, "pause")
        if (moving && lastSession == Session.PAUSED) event(tS, "resume")
        lastSession = s.session
        if (!moving) return

        val label = label(s.session, s.segmentLabel, s.interval, s.intervalKind, s.intervalDrive, s.round)
        if (label != lastLabel) {
            event(tS, "segment", label)
            lastLabel = label
        }

        val sec = tS.toLong()
        if (sec <= lastRowSec || rows.size >= MAX_ROWS) return
        lastRowSec = sec
        rows.add(doubleArrayOf(sec.toDouble(), s.distance, s.speed, s.incline, s.pulse.toDouble()))
    }

    private fun event(tS: Double, type: String, label: String? = null) {
        val o = JSONObject().put("tS", Math.round(tS)).put("type", type)
        if (label != null) o.put("label", label)
        events.put(o)
    }

    /**
     * The walk has ended and was worth recording. Writes it for the phone.
     *
     * Skipped when the walk can't be dated ([startedAtMs] 0, see
     * MainActivity.sessionStartWall): Health needs a real time, and a walk
     * filed under 2010 is worse than one that stays on the console.
     */
    @Synchronized
    fun finish(
        personId: String, startedAtMs: Long, nowUptimeMs: Long, activeS: Double,
        distanceM: Double, climbM: Double, boardKcal: Double,
        avgHr: Int, maxHr: Int, plan: String, machine: String,
    ) {
        if (personId.isBlank() || rows.isEmpty()) return
        if (startedAtMs <= 0L) {
            Log.i(TAG, "walk has no trustworthy start time — not kept for the phone")
            return
        }
        val summary = JSONObject()
            .put("id", id)
            .put("personId", personId)
            .put("startedAtMs", startedAtMs)
            .put("endedAtMs", startedAtMs + (nowUptimeMs - startUptime))
            .put("activeS", Math.round(activeS))
            .put("distanceM", Math.round(distanceM))
            .put("climbM", Math.round(climbM))
            .put("boardKcal", Math.round(boardKcal))
            .put("avgHr", avgHr)
            .put("maxHr", maxHr)
            .put("plan", plan)
            .put("machine", machine)
        val trace = JSONArray()
        for (r in rows) {
            trace.put(JSONArray()
                .put(r[0].toLong())
                .put(Math.round(r[1] * 10) / 10.0)
                .put(Math.round(r[2] * 10) / 10.0)
                .put(Math.round(r[3] * 10) / 10.0)
                .put(r[4].toInt()))
        }
        val walk = JSONObject()
            .put("summary", summary)
            .put("events", JSONArray(events.toString()))
            .put("trace", JSONObject().put("columns", COLUMNS).put("rows", trace))
        try {
            val tmp = File(dir, "$id.json.tmp")
            tmp.writeText(walk.toString())
            if (!tmp.renameTo(File(dir, "$id.json"))) tmp.delete()
            Log.i(TAG, "kept walk $id for the phone (${rows.size} rows)")
        } catch (e: Exception) {
            Log.w(TAG, "could not keep walk for the phone (${e.message})")
        }
        trim()
        startUptime = 0L     // finished; ticks until the next begin() are ignored
    }

    // --- serving -------------------------------------------------------------------

    /** One person's walks the phone hasn't confirmed yet, oldest first. */
    fun pending(personId: String): List<JSONObject> =
        files().mapNotNull { read(it)?.optJSONObject("summary") }
            .filter { it.optString("personId") == personId }
            .sortedBy { it.optLong("startedAtMs") }

    /** The whole walk, if it is this person's. */
    fun walk(id: String, personId: String): String? {
        if (!SAFE_ID.matches(id)) return null
        val f = File(dir, "$id.json")
        val o = read(f) ?: return null
        return if (o.optJSONObject("summary")?.optString("personId") == personId) o.toString() else null
    }

    /** The phone has it. The summary in history.json stays. */
    fun saved(id: String, personId: String): Boolean {
        if (walk(id, personId) == null) return false
        return File(dir, "$id.json").delete()
    }

    private fun files(): List<File> =
        dir.listFiles { f -> f.name.endsWith(".json") }?.toList() ?: emptyList()

    private fun read(f: File): JSONObject? = try {
        if (f.exists()) JSONObject(f.readText()) else null
    } catch (e: Exception) {
        Log.w(TAG, "unreadable trace ${f.name} (${e.message})")
        null
    }

    private fun trim() {
        val all = files().sortedByDescending { it.lastModified() }
        for (old in all.drop(KEEP)) old.delete()
    }

    companion object {
        private const val TAG = "StrideTrace"
        const val KEEP = 30
        /** Six hours at 1 Hz. A walk longer than that has bigger problems. */
        const val MAX_ROWS = 6 * 3600

        /**
         * What the phone should call this stretch. Intervals go by what the belt
         * is doing, not by the plan: open ones have no plan to read, and a lead-in
         * after RESUME is still recovery.
         */
        internal fun label(session: Int, segment: String, interval: String,
                           kind: String, drive: String, round: Int): String = when {
            session == Session.WARMUP -> "Warm up"
            session == Session.COOLDOWN -> "Cool down"
            interval == "work" ->
                if ((if (kind == Intervals.HEART) drive else kind) == Intervals.HILLS) "Climb" else "Work"
            interval.isNotEmpty() -> if (round > 0) "Recover" else "Easy"
            else -> segment.ifBlank { "Walk" }
        }

        private val COLUMNS = JSONArray(listOf("tS", "distanceM", "speedKph", "gradePct", "hrBpm"))
        private val SAFE_ID = Regex("[0-9a-f-]{36}")
    }
}
