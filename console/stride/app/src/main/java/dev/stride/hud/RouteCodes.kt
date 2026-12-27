package dev.stride.hud

import org.json.JSONArray
import org.json.JSONObject
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import javax.net.ssl.SSLException

/**
 * Fetches a route from theidea.works by its code.
 *
 * One request, when somebody types a code, and the answer is kept on disk by [Routes].
 * Nothing about the treadmill or the person is sent. What comes back is checked as if
 * a stranger wrote it, because one may have: these numbers go on to tilt the deck.
 */
object RouteCodes {
    private const val BASE = "https://theidea.works/stride/api/routes/"
    /** No vowels, and nothing that reads two ways. The website makes codes from the same letters. */
    const val LETTERS = "BCDFGHJKMNPQRTVWXY234579"
    private const val MAX_BYTES = 400_000
    private const val MAX_SEGMENTS = 8000

    /** What went wrong, in words for the screen. */
    class Trouble(message: String) : Exception(message)

    /** "k7qm2p" and "K7Q M2P" are both K7Q-M2P. Null when it can't be a code. */
    fun tidy(typed: String): String? {
        val c = typed.uppercase().filter { it.isLetterOrDigit() }
        if (c.length != 6 || c.any { it !in LETTERS }) return null
        return c.substring(0, 3) + "-" + c.substring(3)
    }

    /** Blocks. Never call it from the page's thread. */
    fun fetch(typed: String): JSONObject {
        val code = tidy(typed) ?: throw Trouble("That isn't a route code. They look like K7Q-M2P.")
        val body: String
        try {
            val c = URL(BASE + code).openConnection() as HttpURLConnection
            try {
                c.connectTimeout = 8000
                c.readTimeout = 8000
                c.instanceFollowRedirects = false
                c.setRequestProperty("User-Agent", "STRIDE")
                when (c.responseCode) {
                    200 -> body = read(c)
                    404 -> throw Trouble("No route has that code. Check it, or it may have run out.")
                    429 -> throw Trouble("Too many tries. Wait a minute, then try again.")
                    else -> throw Trouble("theidea.works isn't answering properly. Try again later.")
                }
            } finally {
                c.disconnect()
            }
        } catch (e: SSLException) {
            throw Trouble("Can't connect safely. Check the treadmill's date and time are right.")
        } catch (e: IOException) {
            throw Trouble("Can't reach theidea.works. Check the treadmill's wifi.")
        }
        return parse(code, body) ?: throw Trouble("That route is damaged, so it wasn't added.")
    }

    private fun read(c: HttpURLConnection): String {
        val out = java.io.ByteArrayOutputStream()
        val buf = ByteArray(8192)
        c.inputStream.use {
            while (true) {
                val n = it.read(buf)
                if (n < 0) break
                out.write(buf, 0, n)
                if (out.size() > MAX_BYTES) throw Trouble("That route is too big for the treadmill.")
            }
        }
        return out.toString("UTF-8")
    }

    /** The route as [Routes] keeps it, rebuilt from checked values, or null. */
    fun parse(code: String, body: String): JSONObject? = try {
        val o = JSONObject(body)
        val segs = o.getJSONArray("segments")
        val clean = JSONArray()
        var at = 0.0
        var climb = 0.0
        var good = segs.length() in 1..MAX_SEGMENTS
        for (i in 0 until if (good) segs.length() else 0) {
            val s = segs.getJSONArray(i)
            val from = s.getDouble(0)
            val to = s.getDouble(1)
            val grade = s.getDouble(2)
            // Joined end to end, forwards, and no steeper than a real deck.
            if (from != at || to <= from || grade < -6.0 || grade > 40.0 || to > 200_000.0) { good = false; break }
            clean.put(JSONArray().put(from).put(to).put(grade))
            climb += maxOf(0.0, grade) * (to - from) / 100
            at = to
        }
        val name = o.optString("name").filter { !it.isISOControl() }.trim().take(40)
        if (!good || at < 200.0) null
        else JSONObject().put("id", "web-$code").put("code", code)
            .put("name", name.ifEmpty { code })
            .put("distance_m", at).put("climb_m", Math.round(climb)).put("segments", clean)
    } catch (e: org.json.JSONException) {
        null
    }
}
