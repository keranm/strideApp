package dev.stride.hud

import android.content.Context
import android.util.Log
import org.json.JSONArray
import org.json.JSONObject
import java.io.File

/**
 * Persists a lightweight transcript of what the coach said on recent workouts.
 *
 * Kept alongside `history.json` in `files/coach_log.json` so after any run you
 * can inspect every coaching line, when it fired, what the belt and heart rate
 * were doing, and whether it came from the console or Home Assistant — without
 * relying on Android's short logcat ring buffer or HA's 5-trace window.
 */
class CoachLog(context: Context) {

    private val file = File(context.filesDir, "coach_log.json")

    private var sessions: MutableList<JSONObject> = mutableListOf()
    private var currentMeta: JSONObject? = null
    private var currentEntries: MutableList<JSONObject> = mutableListOf()

    init {
        try {
            if (file.exists()) {
                val arr = JSONArray(file.readText().trim().ifBlank { "[]" })
                for (i in 0 until arr.length()) {
                    arr.optJSONObject(i)?.let { sessions.add(it) }
                }
            }
        } catch (e: Exception) {
            Log.w(TAG, "coach log unreadable (${e.message}) — starting empty")
        }
    }

    @Synchronized
    fun begin(who: String, plan: String, voice: String, talk: String, units: String) {
        currentEntries = mutableListOf()
        currentMeta = JSONObject()
            .put("who", who)
            .put("plan", plan)
            .put("voice", voice)
            .put("talk", talk)
            .put("units", units)
    }

    @Synchronized
    fun record(
        s: Snapshot,
        kind: String,
        line: String,
        source: String,
        hasAudio: Boolean = false,
    ) {
        if (line.isBlank()) return
        if (currentMeta == null) {
            begin(s.who, s.plan, "", "", "")
        }
        currentEntries.add(
            JSONObject()
                .put("elapsed", Math.round(s.elapsed))
                .put("distance", Math.round(s.distance))
                .put("speed", Math.round(s.speed * 10.0) / 10.0)
                .put("incline", Math.round(s.incline * 10.0) / 10.0)
                .put("pulse", s.pulse)
                .put("segment", s.segment)
                .put("kind", kind)
                .put("source", source)
                .put("audio", hasAudio)
                .put("line", line)
        )
    }

    /** Mark the most recent matching entry as having played TTS audio. */
    @Synchronized
    fun markLastAudio(kind: String) {
        for (i in currentEntries.indices.reversed()) {
            val e = currentEntries[i]
            if (kind.isEmpty() || e.optString("kind") == kind) {
                e.put("audio", true)
                return
            }
        }
    }

    /** Flush the current workout's transcript to disk (newest first, capped at [KEEP]). */
    @Synchronized
    fun finish(startedAt: Long, elapsedSec: Double, distanceM: Double) {
        val meta = currentMeta ?: return
        if (currentEntries.isEmpty()) {
            currentMeta = null
            return
        }
        val entriesArr = JSONArray()
        for (e in currentEntries) entriesArr.put(e)
        meta.put("startedAt", startedAt)
            .put("elapsed", Math.round(elapsedSec))
            .put("distance", Math.round(distanceM))
            .put("count", currentEntries.size)
            .put("entries", entriesArr)

        sessions.add(0, meta)
        while (sessions.size > KEEP) sessions.removeAt(sessions.lastIndex)
        currentMeta = null
        currentEntries = mutableListOf()
        save()
    }

    @Synchronized
    fun discard() {
        currentMeta = null
        currentEntries = mutableListOf()
    }

    private fun save() {
        val arr = JSONArray()
        for (s in sessions) arr.put(s)
        try {
            val tmp = File(file.parentFile, "coach_log.json.tmp")
            tmp.writeText(arr.toString())
            if (!tmp.renameTo(file)) {
                file.writeText(arr.toString())
                tmp.delete()
            }
        } catch (e: Exception) {
            Log.w(TAG, "could not save coach log (${e.message})")
        }
    }

    companion object {
        private const val TAG = "StrideCoachLog"
        const val KEEP = 15
    }
}
