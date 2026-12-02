package dev.mygo.cloudmusic.audio

import android.content.Context
import android.media.AudioAttributes
import android.media.SoundPool
import java.io.ByteArrayOutputStream
import java.io.File
import kotlin.math.PI
import kotlin.math.exp
import kotlin.math.sin

/**
 * The key sound the game plays when a note connects. The tick is written once
 * into the cache as a tiny wav, then kept in a SoundPool: a hit costs one
 * `play`, not a decoder start, so it lands with the finger instead of after it.
 */
class GameSounds(context: Context) {
    private val app = context.applicationContext
    private val pool: SoundPool? = runCatching {
        SoundPool.Builder()
            .setMaxStreams(8)
            .setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_GAME)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build()
            )
            .build()
    }.getOrNull()

    private var sample = 0
    private var ready = false

    init {
        pool?.setOnLoadCompleteListener { _, id, status ->
            ready = status == 0
            sample = id
        }
        runCatching {
            // Versioned name: a rebuilt sample must not be shadowed by the
            // wav an older build left in the cache.
            val file = File(app.cacheDir, "key-tick-3.wav")
            if (!file.exists() || file.length() < 512) file.writeBytes(_tick())
            pool?.load(file.absolutePath, 1)
        }
    }

    fun play() {
        if (!ready || sample == 0) return
        // Full stream volume: the sample itself is mixed quiet, and the
        // player asked for a key sound that cuts through the song.
        pool?.play(sample, 1f, 1f, 1, 0, 1f)
    }

    /**
     * 44.1 kHz mono 16-bit. A 60 ms knock: a 120 Hz body under a bright
     * 880/1760 Hz attack, so the tick carries over the song instead of
     * disappearing into it. Peak-normalised to full scale (the player asked
     * for it louder; a SoundPool stream cannot exceed 1.0, so the extra
     * loudness has to come from the waveform's own energy).
     */
    private fun _tick(): ByteArray {
        val rate = 44100
        val count = rate * 60 / 1000
        val pcm = ByteArray(count * 2)
        val noise = java.util.Random(7)
        val raw = DoubleArray(count)
        var peak = 0.0
        for (i in 0 until count) {
            val t = i.toDouble() / rate
            val body = exp(-t * 48.0) * (1.0 - exp(-t * 6000.0))
            val click = exp(-t * 700.0) * 0.6
            val thump = sin(2 * PI * 120.0 * t) * 0.85 * exp(-t * 30.0)
            val tone = sin(2 * PI * 880.0 * t) * 0.6 +
                sin(2 * PI * 1760.0 * t) * 0.3
            val s = tone * body + thump + (noise.nextDouble() * 2 - 1) * click
            raw[i] = s
            if (kotlin.math.abs(s) > peak) peak = kotlin.math.abs(s)
        }
        val gain = if (peak > 1e-6) 0.99 / peak else 1.0
        for (i in 0 until count) {
            val v = (raw[i] * gain * Short.MAX_VALUE).toInt()
                .coerceIn(-32768, 32767)
            pcm[i * 2] = (v and 0xFF).toByte()
            pcm[i * 2 + 1] = ((v shr 8) and 0xFF).toByte()
        }

        val out = ByteArrayOutputStream()
        val dataSize = pcm.size
        fun le32(v: Int) {
            out.write(v and 0xFF)
            out.write((v shr 8) and 0xFF)
            out.write((v shr 16) and 0xFF)
            out.write((v shr 24) and 0xFF)
        }
        fun le16(v: Int) {
            out.write(v and 0xFF)
            out.write((v shr 8) and 0xFF)
        }
        out.write("RIFF".toByteArray())
        le32(36 + dataSize)
        out.write("WAVE".toByteArray())
        out.write("fmt ".toByteArray())
        le32(16)
        le16(1)          // PCM
        le16(1)          // mono
        le32(rate)
        le32(rate * 2)   // byte rate
        le16(2)          // block align
        le16(16)         // bits
        out.write("data".toByteArray())
        le32(dataSize)
        out.write(pcm)
        return out.toByteArray()
    }
}
