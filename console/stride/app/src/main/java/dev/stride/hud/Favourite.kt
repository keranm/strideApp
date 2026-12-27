package dev.stride.hud

import org.json.JSONObject

/**
 * Somebody's favourite workout: how to start it again, and nothing else.
 *
 * Kept as text on the [Settings.Person]. Two of them are the same workout when
 * the text is the same, which is what the button on the end screen goes by.
 */
object Favourite {
    const val GUIDED = "guided"
    const val ROUTE = "route"
    const val INTERVALS = "intervals"

    fun guided(id: String, minutes: Int): String =
        JSONObject().put("kind", GUIDED).put("id", id).put("minutes", minutes.coerceAtLeast(0)).toString()

    fun route(id: String, loop: Boolean): String =
        JSONObject().put("kind", ROUTE).put("id", id).put("loop", loop).toString()

    /** Only the numbers this kind uses, so a leftover one cannot tell two apart. */
    fun intervals(s: Intervals.Setup): String {
        val o = numbers(s).put("kind", INTERVALS).put("id", s.id)
        if (!s.drivesSpeed) { o.remove("workKph"); o.remove("easyKph") }
        if (!s.drivesGrade) o.remove("workGrade")
        return o.toString()
    }

    /** The parts of a program somebody can change. */
    fun numbers(s: Intervals.Setup): JSONObject = JSONObject()
        .put("workKph", round(s.workKph)).put("easyKph", round(s.easyKph))
        .put("workGrade", round(s.workGrade)).put("workSec", s.workSec)
        .put("easySec", s.easySec).put("rounds", s.rounds)
        .also { if (s.kind == Intervals.HEART) it.put("drive", s.drive).put("workBpm", s.workBpm).put("easyBpm", s.easyBpm) }

    fun read(text: String): JSONObject? =
        try { if (text.isBlank()) null else JSONObject(text) } catch (e: Exception) { null }

    private fun round(v: Double) = Math.round(v * 100) / 100.0
}
