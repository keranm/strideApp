package dev.stride.hud

import android.content.Context
import android.util.Log
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import java.io.File

/**
 * Routes converted from real outdoor walks, cached on the console.
 *
 * These arrive over MQTT from Home Assistant, which got them from the phone.
 * They are **cached to disk on arrival**, and that is the whole reason this
 * class exists rather than a `@Volatile` field like the one holding the person
 * registry: the console can boot with no network at all. A route fetched at
 * workout time would not be there, and the failure would arrive at the worst
 * possible moment — standing on the belt, having chosen a walk.
 *
 * MQTT retains the topic, so a console that boots *with* a network gets the
 * routes from the broker without Home Assistant needing to be up. The disk copy
 * covers the case where the broker is unreachable too.
 *
 * There is no GPS here and never will be. What arrives is a gradient profile:
 * `[startM, endM, incline]` triples against distance travelled. The phone
 * discards the track before sending — see `iOS.md`.
 */
class Routes(context: Context) {

    private val file = File(context.filesDir, "routes.json")

    @Volatile
    private var raw: String = "[]"

    /**
     * Routes sent straight from Stride Companion, per person: `{personId: [route…]}`.
     *
     * A separate file because Home Assistant's payload replaces [raw] wholesale,
     * and MQTT redelivers it on every connect. Kept together, the phone's routes
     * would vanish each time the console reached the broker.
     */
    private val phoneFile = File(context.filesDir, "phone-routes.json")

    @Volatile
    private var phone: JSONObject = JSONObject()

    /** Routes fetched by code, newest first. A sync replaces the files above, never this one. */
    private val webFile = File(context.filesDir, "web-routes.json")

    @Volatile
    private var web: JSONArray = JSONArray()

    /**
     * Ids of synced routes somebody took off this treadmill.
     *
     * Home Assistant and the phone send their whole list every time they connect, so
     * deleting one here would only last until the next sync. It is hidden instead.
     */
    private val hiddenFile = File(context.filesDir, "hidden-routes.json")

    @Volatile
    private var hidden: Set<String> = emptySet()

    init {
        web = try {
            if (webFile.exists()) JSONArray(webFile.readText()) else JSONArray()
        } catch (e: Exception) {
            Log.w(TAG, "web routes unreadable (${e.message})")
            JSONArray()
        }
        hidden = try {
            if (hiddenFile.exists()) strings(JSONArray(hiddenFile.readText())) else emptySet()
        } catch (e: Exception) {
            emptySet()
        }
        raw = try {
            if (file.exists()) file.readText() else "[]"
        } catch (e: Exception) {
            Log.w(TAG, "cache unreadable (${e.message})")
            "[]"
        }
        phone = try {
            if (phoneFile.exists()) JSONObject(phoneFile.readText()) else JSONObject()
        } catch (e: Exception) {
            Log.w(TAG, "phone routes unreadable (${e.message})")
            JSONObject()
        }
        Log.i(TAG, "loaded ${count()} route(s) from disk")
    }

    /**
     * One person's routes from their phone, replacing what that phone sent before.
     * Malformed entries are dropped rather than letting one break the picker.
     */
    @Synchronized
    fun acceptPhone(personId: String, routes: JSONArray) {
        val clean = JSONArray()
        for (i in 0 until routes.length()) {
            val o = routes.optJSONObject(i) ?: continue
            val segs = o.optJSONArray("segments") ?: continue
            if (o.optString("id").isBlank() || segs.length() == 0) continue
            clean.put(o)
        }
        val next = JSONObject(phone.toString()).put(personId, clean)
        phone = next
        try {
            phoneFile.writeText(next.toString())
        } catch (e: Exception) {
            Log.w(TAG, "cannot write phone routes (${e.message})")
        }
        Log.i(TAG, "phone routes for $personId: ${clean.length()}")
    }

    private fun strings(a: JSONArray): Set<String> =
        (0 until a.length()).mapTo(LinkedHashSet()) { a.optString(it) }

    private fun keep(file: File, text: String) {
        try { file.writeText(text) } catch (e: Exception) { Log.w(TAG, "cannot write ${file.name} (${e.message})") }
    }

    /** A route fetched by code. Fetching it again replaces it and puts it first. */
    @Synchronized
    fun addWeb(route: JSONObject) {
        val next = JSONArray().put(route)
        for (i in 0 until web.length()) {
            val o = web.optJSONObject(i) ?: continue
            if (o.optString("id") != route.optString("id") && next.length() < MAX_WEB) next.put(o)
        }
        web = next
        keep(webFile, next.toString())
        Log.i(TAG, "added ${route.optString("id")}")
    }

    /** Take a route off this treadmill, wherever it came from. */
    @Synchronized
    fun remove(id: String) {
        val next = JSONArray()
        for (i in 0 until web.length()) web.optJSONObject(i)?.let { if (it.optString("id") != id) next.put(it) }
        if (next.length() < web.length()) {
            web = next
            keep(webFile, next.toString())
        } else {
            hidden = hidden + id
            keep(hiddenFile, JSONArray(hidden).toString())
        }
        Log.i(TAG, "removed $id")
    }

    /** Synced routes that were removed here and would otherwise be showing. */
    fun hiddenCount(): Int {
        val all = synced()
        return (0 until all.length()).count { all.optJSONObject(it)?.optString("id") in hidden }
    }

    @Synchronized
    fun unhide() {
        hidden = emptySet()
        hiddenFile.delete()
    }

    /** What the treadmill offers: routes added by code, then the synced ones, less any removed. */
    private fun merged(): JSONArray {
        val out = JSONArray()
        for (i in 0 until web.length()) web.optJSONObject(i)?.let { out.put(it) }
        val rest = synced()
        for (i in 0 until rest.length()) {
            val o = rest.optJSONObject(i) ?: continue
            if (o.optString("id") !in hidden) out.put(o)
        }
        return out
    }

    /** Home Assistant's routes, then every phone's, as one array. */
    private fun synced(): JSONArray {
        val out = try { JSONArray(raw) } catch (e: Exception) { JSONArray() }
        val seen = HashSet<String>()
        for (i in 0 until out.length()) out.optJSONObject(i)?.optString("id")?.let { seen.add(it) }
        val keys = phone.keys()
        while (keys.hasNext()) {
            val arr = phone.optJSONArray(keys.next()) ?: continue
            for (i in 0 until arr.length()) {
                val o = arr.optJSONObject(i) ?: continue
                if (seen.add(o.optString("id"))) out.put(o)
            }
        }
        return out
    }

    /**
     * A payload from Home Assistant.
     *
     * Validated before it replaces anything. A malformed payload that
     * overwrote the cache would take the routes away until the phone next
     * synced, and the console would have thrown away a good copy to store a bad
     * one — so a parse failure keeps what is already here and says so.
     */
    fun accept(payload: String) {
        val text = payload.trim().ifBlank { "[]" }
        try {
            JSONArray(text)
        } catch (e: JSONException) {
            Log.w(TAG, "ignoring unparseable payload (${e.message})")
            return
        }
        raw = text
        try {
            file.writeText(text)
            Log.i(TAG, "cached ${count()} route(s)")
        } catch (e: Exception) {
            // Held in memory regardless. Losing the cache costs the routes on
            // the next cold boot; refusing the update would cost them now.
            Log.w(TAG, "cannot write cache (${e.message})")
        }
    }

    /** The array as it will be handed to the UI. */
    fun json(): String = merged().toString()

    fun count(): Int = merged().length()

    /**
     * One route by id, or null.
     *
     * Kept here rather than in JavaScript because Kotlin has to resolve the
     * chosen route into plan steps anyway, and two parsers for one format is
     * one more than the format deserves.
     */
    fun byId(id: String): Route? {
        try {
            val arr = merged()
            for (i in 0 until arr.length()) {
                val o = arr.getJSONObject(i)
                if (o.optString("id") != id) continue
                val segs = o.optJSONArray("segments") ?: return null
                val out = ArrayList<Route.Segment>(segs.length())
                for (j in 0 until segs.length()) {
                    val t = segs.optJSONArray(j) ?: continue
                    if (t.length() < 3) continue
                    out.add(Route.Segment(t.getDouble(0), t.getDouble(1),
                                          t.getDouble(2)))
                }
                if (out.isEmpty()) return null
                return Route(id = id,
                             name = o.optString("name", "Route"),
                             distanceM = o.optDouble("distance_m", out.last().endM),
                             climbM = o.optDouble("climb_m", 0.0),
                             segments = out)
            }
        } catch (e: Exception) {
            Log.w(TAG, "cannot read route $id (${e.message})")
        }
        return null
    }

    companion object {
        private const val TAG = "StrideRoutes"
        private const val MAX_WEB = 100
    }
}

/**
 * A route as the deck will walk it.
 *
 * Segments are in **metres travelled**, not seconds elapsed, and that is the
 * substantive difference from `Plan.Template`. Replaying a route on a clock
 * while walking slower indoors than out means hitting the hill late and never
 * finishing the route; driving it by distance means the ground arrives where it
 * did outdoors however fast you take it.
 */
data class Route(
    val id: String,
    val name: String,
    val distanceM: Double,
    val climbM: Double,
    val segments: List<Segment>,
) {
    data class Segment(val startM: Double, val endM: Double, val incline: Double)

    /**
     * The same route walked out and then walked home.
     *
     * A recorded walk is usually one way — the 30 minutes from the hospital to
     * the front door is a fine walk and a poor workout, because it is over when
     * you have done it once. Turning round is what you would do outdoors, and
     * it is a different walk from going round twice: the hill you climbed on
     * the way out is the hill you come down on the way back, and the flat bit
     * you enjoyed at the start is the drag at the end.
     *
     * So the return leg is the outbound one **reversed and inverted**, not
     * repeated. At `distanceM + x` you are standing where you were at
     * `distanceM - x`, facing the other way, which is exactly what negating the
     * gradient means.
     *
     * Two honest limitations, both the machine's rather than this function's:
     *
     *  * **The deck stops at −3%.** Come back down anything steeper than that
     *    and the descent is clamped, by the same `coerceIn` every route goes
     *    through. A 9% climb on the way out is a 3% descent on the way home.
     *    The ascents are untouched, because nothing outdoors was steeper going
     *    down than the deck can climb going up.
     *  * **Climb is recomputed, not doubled.** Total ascent over an out-and-back
     *    is the outbound ascent plus the outbound *descent*, which for a route
     *    that does not end where it started is not twice anything. It comes out
     *    as the sum of the absolute rise of every segment.
     *
     * Per walk, never stored: the loop button on the picker chooses it for this
     * session and the cached route is untouched.
     */
    fun outAndBack(): Route {
        val total = distanceM
        val back = segments.asReversed().map {
            Segment(startM = total + (total - it.endM),
                    endM = total + (total - it.startM),
                    incline = -it.incline)
        }
        val ascent = segments.sumOf { Math.abs(it.incline) / 100.0 * (it.endM - it.startM) }
        return copy(name = "$name, there and back",
                    distanceM = total * 2,
                    climbM = ascent,
                    segments = segments + back)
    }

    /** The incline at a given distance into the walk. */
    fun inclineAt(metres: Double): Double {
        if (segments.isEmpty()) return 0.0
        for (s in segments) if (metres < s.endM) return s.incline
        return segments.last().incline
    }

    /** How far through, 0..1. Used for the progress the HUD already shows. */
    fun progressAt(metres: Double): Double =
        if (distanceM <= 0) 0.0 else (metres / distanceM).coerceIn(0.0, 1.0)
}
