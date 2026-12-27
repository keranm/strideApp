package dev.stride.hud

import android.content.Context
import android.media.AudioAttributes
import android.media.SoundPool
import android.os.SystemClock
import android.util.Log

/**
 * Plays the recorded lines in assets/voice, one folder for each voice.
 *
 * A SoundPool, because the countdown has to land on the second and a
 * MediaPlayer takes a while to get going. Everything is decoded up front.
 */
class ClipPlayer(private val context: Context) {
    private val pool = SoundPool.Builder().setMaxStreams(2).setAudioAttributes(
        AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_MEDIA)
            .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH).build()).build()
    private val ids = HashMap<String, Int>()
    private val lengthMs = HashMap<String, Long>()
    private val ready = java.util.Collections.synchronizedSet(HashSet<Int>())
    private var stream = 0
    private var busyUntil = 0L
    private var voice = ""
    private var sample = 0

    init {
        pool.setOnLoadCompleteListener { _, id, status ->
            synchronized(this) {
                if (status == 0) ready.add(id)
                if (id == sample) { sample = 0; play(SAMPLE, urgent = true) }
            }
        }
    }

    /** Speak as [name] from now on, saying a line to show who that is if [demo]. */
    @Synchronized fun use(name: String, demo: Boolean = false) {
        if (name == voice) return
        stop()
        ids.values.forEach { pool.unload(it) }
        ids.clear(); lengthMs.clear(); ready.clear()
        voice = name
        if (name == Settings.VOICE_OFF) return
        for (clip in Prompter.ALL) try {
            context.assets.openFd("voice/$name/$clip.mp3").use {
                lengthMs[clip] = it.length * 8000 / BITS_PER_SEC
                val id = pool.load(it, 1)
                ids[clip] = id
                if (demo && clip == SAMPLE) sample = id
            }
        } catch (e: java.io.IOException) { /* not in this build */ }
        Log.i(TAG, "voice: $name, ${ids.size} of ${Prompter.ALL.size} clips")
    }

    val speaking: Boolean get() = SystemClock.elapsedRealtime() < busyUntil

    /** False if there is no such clip, or something else is being said and this can wait. */
    @Synchronized fun play(clip: String, urgent: Boolean): Boolean {
        val id = ids[clip] ?: return false
        if (id !in ready || (speaking && !urgent)) return false
        if (speaking) pool.stop(stream)
        stream = pool.play(id, 1f, 1f, 1, 0, 1f)
        if (stream == 0) return false
        busyUntil = SystemClock.elapsedRealtime() + (lengthMs[clip] ?: 0L)
        return true
    }

    @Synchronized fun stop() {
        if (speaking) pool.stop(stream)
        busyUntil = 0L
    }

    fun close() = pool.release()

    private companion object {
        const val TAG = FitProConnection.TAG
        const val SAMPLE = "start2"
        /** What the clips are encoded at. */
        const val BITS_PER_SEC = 96_000L
    }
}
