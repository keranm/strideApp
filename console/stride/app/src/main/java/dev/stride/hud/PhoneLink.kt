package dev.stride.hud

import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.net.nsd.NsdManager
import android.net.nsd.NsdServiceInfo
import android.util.Log
import org.json.JSONArray
import org.json.JSONObject
import java.io.BufferedInputStream
import java.io.ByteArrayOutputStream
import java.io.InputStream
import java.net.ServerSocket
import java.net.Socket
import java.security.MessageDigest
import java.security.SecureRandom
import java.util.UUID
import java.util.concurrent.Executors

/**
 * Stride Companion's way in: a small HTTP server on the local network,
 * announced with Bonjour, speaking the app's CONTRACT.md. Off unless
 * Settings turns it on: the app is still on its way to the App Store.
 *
 * **What it can't do.** Nothing here touches the belt, the deck or the
 * session. A phone can read its own person's walks, hand over a weight and an
 * age, and replace its own routes. Every walk is still started by a hand on
 * the console.
 *
 * **Pairing is decided at the treadmill.** A phone asks, the console shows the
 * phone's name and a code, and the person standing there taps their own name
 * (or Cancel). Requests are refused while a walk is under way, so a dialog can
 * never cover the belt controls. The token the phone gets is stored here only
 * as a hash.
 *
 * Plain sockets rather than a server library: the app avoids dependencies, and
 * one request per connection with `Connection: close` is all the phone needs.
 */
class PhoneLink(context: Context, private val host: Host, private val trace: WalkTrace) {

    /** What the link needs from the console. Called from server threads. */
    interface Host {
        fun machineName(): String
        fun appVersion(): String
        fun people(): List<Settings.Person>
        /** False mid-walk: no dialog may appear over the belt controls. */
        fun pairingAllowed(): Boolean
        /** Show the code; [answer] gets a person id, or null for Cancel. Main thread. */
        fun askToPair(code: String, phoneName: String, answer: (String?) -> Unit)
        fun closePairing()
        fun applyProfile(personId: String, weightKg: Double?, age: Int?)
        fun acceptRoutes(personId: String, routes: JSONArray)
        /** This person's older walks, summaries only, oldest first or any order. */
        fun history(personId: String): List<JSONObject>
        /** What the belt is doing now, for tagging a form clip. Read only. */
        fun live(): JSONObject
        /** A form cue from the phone, for the coach to show and say. */
        fun cue(personId: String, line: String, detail: String): JSONObject
    }

    private val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
    private val nsd = context.getSystemService(Context.NSD_SERVICE) as NsdManager
    private val connectivity = context.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
    /** Made by [start], since [stop] ends it and Settings can turn the link on again. */
    @Volatile private var pool = Executors.newFixedThreadPool(3)
    private val random = SecureRandom()

    @Volatile private var server: ServerSocket? = null
    @Volatile private var registration: NsdManager.RegistrationListener? = null
    private var networkCallback: ConnectivityManager.NetworkCallback? = null

    val consoleId: String = prefs.getString(CONSOLE_ID, null)
        ?: UUID.randomUUID().toString().also { prefs.edit().putString(CONSOLE_ID, it).apply() }

    // --- lifecycle -------------------------------------------------------------------

    @Synchronized
    fun start() {
        if (server != null) return
        if (pool.isShutdown) pool = Executors.newFixedThreadPool(3)
        val socket = try { ServerSocket(0) } catch (e: Exception) {
            Log.w(TAG, "cannot open a port (${e.message}) — no phone link")
            return
        }
        server = socket
        Thread({ acceptLoop(socket) }, "stride-phone-link").apply { isDaemon = true }.start()
        Log.i(TAG, "listening on port ${socket.localPort}")
        announce()
        // The console often boots before the wifi does, and an announcement
        // made with no network reaches nobody. Announce again when it arrives.
        networkCallback = object : ConnectivityManager.NetworkCallback() {
            override fun onAvailable(network: Network) { announce() }
        }.also {
            try { connectivity.registerDefaultNetworkCallback(it) } catch (e: Exception) {
                Log.w(TAG, "no network callback (${e.message})")
            }
        }
    }

    @Synchronized
    fun stop() {
        networkCallback?.let { try { connectivity.unregisterNetworkCallback(it) } catch (_: Exception) {} }
        networkCallback = null
        withdraw()
        try { server?.close() } catch (_: Exception) {}
        server = null
        pool.shutdownNow()
    }

    @Synchronized
    private fun announce() {
        val port = server?.localPort ?: return
        withdraw()
        // Read outside apply: inside it, `host` is NsdServiceInfo's own address field.
        val name = host.machineName()
        val info = NsdServiceInfo().apply {
            serviceName = name
            serviceType = SERVICE_TYPE
            this.port = port
            setAttribute("api", "1")
            setAttribute("id", consoleId)
            setAttribute("model", name)
        }
        val listener = object : NsdManager.RegistrationListener {
            override fun onServiceRegistered(s: NsdServiceInfo) { Log.i(TAG, "announced as '${s.serviceName}'") }
            override fun onRegistrationFailed(s: NsdServiceInfo, code: Int) { Log.w(TAG, "announce failed ($code)") }
            override fun onServiceUnregistered(s: NsdServiceInfo) {}
            override fun onUnregistrationFailed(s: NsdServiceInfo, code: Int) {}
        }
        try {
            nsd.registerService(info, NsdManager.PROTOCOL_DNS_SD, listener)
            registration = listener
        } catch (e: Exception) {
            Log.w(TAG, "cannot announce (${e.message})")
        }
    }

    @Synchronized
    private fun withdraw() {
        registration?.let { try { nsd.unregisterService(it) } catch (_: Exception) {} }
        registration = null
    }

    // --- HTTP --------------------------------------------------------------------------

    private class Request(val method: String, val path: String, val headers: Map<String, String>, val body: String)
    private class Response(val status: Int, val body: String? = null)

    private fun acceptLoop(socket: ServerSocket) {
        while (!socket.isClosed) {
            val client = try { socket.accept() } catch (e: Exception) { break }
            try { pool.execute { serve(client) } } catch (e: Exception) { client.close() }
        }
    }

    private fun serve(client: Socket) {
        client.use { s ->
            s.soTimeout = 10_000
            val response = try {
                val req = read(BufferedInputStream(s.getInputStream())) ?: return
                route(req)
            } catch (e: Exception) {
                Log.w(TAG, "request failed (${e.message})")
                error(400, "bad_request", "That request couldn't be read.")
            }
            val body = response.body?.toByteArray(Charsets.UTF_8) ?: ByteArray(0)
            val head = buildString {
                append("HTTP/1.1 ${response.status} ${reason(response.status)}\r\n")
                if (response.body != null) append("Content-Type: application/json; charset=utf-8\r\n")
                append("Content-Length: ${body.size}\r\nConnection: close\r\n\r\n")
            }
            s.getOutputStream().apply { write(head.toByteArray(Charsets.ISO_8859_1)); write(body); flush() }
        }
    }

    private fun read(input: InputStream): Request? {
        val headBytes = ByteArrayOutputStream()
        var matched = 0
        while (matched < 4) {
            val b = input.read()
            if (b < 0) return null
            headBytes.write(b)
            if (headBytes.size() > MAX_HEAD) throw IllegalStateException("headers too large")
            matched = when {
                (matched == 0 || matched == 2) && b == '\r'.code -> matched + 1
                (matched == 1 || matched == 3) && b == '\n'.code -> matched + 1
                b == '\r'.code -> 1
                else -> 0
            }
        }
        val lines = headBytes.toString("ISO-8859-1").split("\r\n")
        val first = lines.first().split(" ")
        if (first.size < 2) return null
        val headers = lines.drop(1).filter { it.contains(':') }
            .associate { it.substringBefore(':').trim().lowercase() to it.substringAfter(':').trim() }
        val length = headers["content-length"]?.toIntOrNull() ?: 0
        if (length > MAX_BODY) throw IllegalStateException("body too large")
        val body = ByteArray(length)
        var got = 0
        while (got < length) {
            val n = input.read(body, got, length - got)
            if (n < 0) break
            got += n
        }
        return Request(first[0], first[1].substringBefore('?'), headers, String(body, 0, got, Charsets.UTF_8))
    }

    private fun route(r: Request): Response {
        val p = r.path.trimEnd('/')
        if (r.method == "GET" && p == "/v1/info") return info()
        if (r.method == "POST" && p == "/v1/pair") return pair(r)
        CONFIRM.matchEntire(p)?.let { if (r.method == "POST") return confirm(it.groupValues[1]) }

        val person = authorised(r) ?: return error(401, "unauthorised", "This phone isn't paired with the treadmill.")
        return when {
            r.method == "GET" && p == "/v1/walks" ->
                ok(JSONObject().put("walks", JSONArray(trace.pending(person.id))))
            r.method == "GET" && p == "/v1/live" -> ok(host.live())
            r.method == "POST" && p == "/v1/cue" -> {
                val body = runCatching { JSONObject(r.body) }.getOrNull()
                val line = body?.optString("line")?.trim().orEmpty().take(160)
                if (line.isEmpty()) error(400, "bad_request", "No line.")
                else ok(host.cue(person.id, line, body?.optString("detail").orEmpty().take(400)))
            }
            r.method == "GET" && p == "/v1/history" ->
                ok(JSONObject().put("walks", JSONArray(host.history(person.id))))
            r.method == "GET" && WALK.matches(p) ->
                trace.walk(WALK.matchEntire(p)!!.groupValues[1], person.id)?.let { Response(200, it) }
                    ?: error(404, "not_found", "No such walk.")
            r.method == "POST" && SAVED.matches(p) -> {
                val id = SAVED.matchEntire(p)!!.groupValues[1]
                if (trace.saved(id, person.id)) Log.i(TAG, "${person.name}'s phone saved walk $id")
                Response(204)
            }
            r.method == "PUT" && p == "/v1/profile" -> {
                val o = JSONObject(r.body.ifBlank { "{}" })
                val weight = if (o.isNull("weightKg")) null else o.optDouble("weightKg").takeIf { it in 20.0..300.0 }
                val age = if (o.isNull("age")) null else o.optInt("age").takeIf { it in 13..100 }
                host.applyProfile(person.id, weight, age)
                Response(204)
            }
            r.method == "PUT" && p == "/v1/routes" -> {
                val routes = JSONObject(r.body.ifBlank { "{}" }).optJSONArray("routes") ?: JSONArray()
                host.acceptRoutes(person.id, routes)
                Response(204)
            }
            r.method == "DELETE" && p == "/v1/pair" -> {
                forget(tokenHash(r) ?: "")
                Log.i(TAG, "${person.name}'s phone unpaired itself")
                Response(204)
            }
            else -> error(404, "not_found", "No such endpoint.")
        }
    }

    private fun info() = ok(JSONObject()
        .put("api", 1).put("consoleId", consoleId).put("model", host.machineName())
        .put("app", host.appVersion()).put("pairing", pending?.let { !it.expired() } ?: false))

    // --- pairing -------------------------------------------------------------------------

    private class Pending(val id: String, val code: String, val phoneId: String, val phoneName: String,
                          val expiresAt: Long) {
        @Volatile var answered = false
        @Volatile var personId: String? = null
        fun expired() = System.currentTimeMillis() > expiresAt
    }

    @Volatile private var pending: Pending? = null

    private fun pair(r: Request): Response {
        if (!host.pairingAllowed())
            return error(409, "busy", "Finish the walk first, then pair from the welcome screen.")
        if (host.people().isEmpty())
            return error(409, "no_people", "Add yourself on the treadmill first: Settings, Users.")
        val o = JSONObject(r.body.ifBlank { "{}" })
        val phoneName = o.optString("phoneName", "A phone").take(40).ifBlank { "A phone" }
        val code = "%06d".format(random.nextInt(1_000_000))
        val p = Pending(UUID.randomUUID().toString(), code, o.optString("phoneId").take(64), phoneName,
                        System.currentTimeMillis() + PAIR_WINDOW_MS)
        pending?.let { host.closePairing() }
        pending = p
        Log.i(TAG, "$phoneName asked to pair")
        host.askToPair(code, phoneName) { personId ->
            p.personId = personId
            p.answered = true
        }
        return ok(JSONObject().put("pairingId", p.id).put("code", code)
            .put("expiresInS", PAIR_WINDOW_MS / 1000))
    }

    private fun confirm(id: String): Response {
        val p = pending?.takeIf { it.id == id } ?: return error(410, "expired", "Pairing has closed. Start again.")
        if (p.expired()) {
            pending = null
            host.closePairing()
            return error(410, "expired", "Pairing has closed. Start again.")
        }
        if (!p.answered) return ok(JSONObject().put("status", "waiting"))
        pending = null
        val person = p.personId?.let { pid -> host.people().firstOrNull { it.id == pid } }
            ?: return error(403, "refused", "Pairing was cancelled on the treadmill.")
        val token = ByteArray(32).also { random.nextBytes(it) }.joinToString("") { "%02x".format(it) }
        remember(sha256(token), person.id, p.phoneId, p.phoneName)
        Log.i(TAG, "${p.phoneName} paired to ${person.name}")
        return ok(JSONObject().put("status", "paired").put("token", token)
            .put("personId", person.id).put("personName", person.name))
    }

    /** True once a phone has paired. */
    fun hasPhones(): Boolean = phones().length() > 0

    // --- tokens ---------------------------------------------------------------------------

    private fun phones(): JSONArray = try { JSONArray(prefs.getString(PHONES, "[]")) } catch (e: Exception) { JSONArray() }

    @Synchronized
    private fun remember(hash: String, personId: String, phoneId: String, phoneName: String) {
        val kept = JSONArray()
        val all = phones()
        for (i in 0 until all.length()) {
            val o = all.getJSONObject(i)
            // The same phone pairing again replaces itself rather than piling up.
            if (phoneId.isNotEmpty() && o.optString("phoneId") == phoneId) continue
            kept.put(o)
        }
        kept.put(JSONObject().put("hash", hash).put("personId", personId).put("phoneId", phoneId)
            .put("phoneName", phoneName).put("pairedAt", System.currentTimeMillis()))
        prefs.edit().putString(PHONES, kept.toString()).apply()
    }

    @Synchronized
    private fun forget(hash: String) {
        val kept = JSONArray()
        val all = phones()
        for (i in 0 until all.length()) all.getJSONObject(i).let { if (it.optString("hash") != hash) kept.put(it) }
        prefs.edit().putString(PHONES, kept.toString()).apply()
    }

    /** Unpair every phone of one person, e.g. when they are removed from the console. */
    @Synchronized
    fun forgetPerson(personId: String) {
        val kept = JSONArray()
        val all = phones()
        for (i in 0 until all.length()) all.getJSONObject(i).let { if (it.optString("personId") != personId) kept.put(it) }
        prefs.edit().putString(PHONES, kept.toString()).apply()
    }

    private fun tokenHash(r: Request): String? =
        r.headers["authorization"]?.takeIf { it.startsWith("Bearer ") }?.let { sha256(it.removePrefix("Bearer ").trim()) }

    /** The person this request's phone is paired to, if they still exist. */
    private fun authorised(r: Request): Settings.Person? {
        val hash = tokenHash(r) ?: return null
        val all = phones()
        for (i in 0 until all.length()) {
            val o = all.getJSONObject(i)
            if (o.optString("hash") == hash) {
                return host.people().firstOrNull { it.id == o.optString("personId") }
            }
        }
        return null
    }

    // --- helpers ----------------------------------------------------------------------------

    private fun ok(o: JSONObject) = Response(200, o.toString())
    private fun error(status: Int, code: String, message: String) =
        Response(status, JSONObject().put("error", code).put("message", message).toString())

    private fun reason(status: Int) = when (status) {
        200 -> "OK"; 204 -> "No Content"; 400 -> "Bad Request"; 401 -> "Unauthorized"
        403 -> "Forbidden"; 404 -> "Not Found"; 409 -> "Conflict"; 410 -> "Gone"; else -> "Error"
    }

    private fun sha256(s: String): String =
        MessageDigest.getInstance("SHA-256").digest(s.toByteArray()).joinToString("") { "%02x".format(it) }

    companion object {
        private const val TAG = "StridePhone"
        const val SERVICE_TYPE = "_stride._tcp"
        private const val PREFS = "stride_phones"
        private const val CONSOLE_ID = "console_id"
        private const val PHONES = "phones"
        const val PAIR_WINDOW_MS = 120_000L
        private const val MAX_HEAD = 16 * 1024
        private const val MAX_BODY = 2 * 1024 * 1024
        private val CONFIRM = Regex("/v1/pair/([0-9a-f-]{36})/confirm")
        private val WALK = Regex("/v1/walks/([0-9a-f-]{36})")
        private val SAVED = Regex("/v1/walks/([0-9a-f-]{36})/saved")
    }
}
