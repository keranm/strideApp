package dev.stride.hud

import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL

/**
 * Asks GitHub which release is the newest, so the first screen can say so.
 *
 * GitHub answers `releases/latest` with a redirect to the newest tag. Reading that one
 * header is the whole check: nothing is downloaded, and nothing about the treadmill or
 * the person is sent. It only ever tells somebody. Installing is still theirs to do.
 */
object Updates {
    private const val LATEST = "https://github.com/keranm/strideApp/releases/latest"
    private val TAG_URL = Regex("""https://github\.com/keranm/strideApp/releases/tag/v(\d{1,4}\.\d{1,4}\.\d{1,4})""")

    /** The newest release, like "1.2.0", or null when it can't be found out. Blocks. */
    fun latest(): String? = try {
        val c = URL(LATEST).openConnection() as HttpURLConnection
        try {
            c.requestMethod = "HEAD"
            c.connectTimeout = 8000
            c.readTimeout = 8000
            c.instanceFollowRedirects = false
            c.setRequestProperty("User-Agent", "STRIDE")
            if (c.responseCode in 301..308) version(c.getHeaderField("Location")) else null
        } finally {
            c.disconnect()
        }
    } catch (e: IOException) {
        null
    }

    /** The version in a release's address. Anything else is null, because this ends up on a page. */
    fun version(address: String?): String? = address?.let { TAG_URL.matchEntire(it)?.groupValues?.get(1) }

    /** By number, not by letter: 1.0.10 is newer than 1.0.9. */
    fun newer(a: String, b: String): Boolean {
        val x = parts(a) ?: return false
        val y = parts(b) ?: return false
        for (i in 0 until 3) if (x[i] != y[i]) return x[i] > y[i]
        return false
    }

    private fun parts(v: String): List<Int>? =
        v.split(".").map { it.toIntOrNull() ?: return null }.takeIf { it.size == 3 }
}
