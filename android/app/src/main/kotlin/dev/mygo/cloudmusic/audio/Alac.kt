package dev.mygo.cloudmusic.audio

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioTrack
import android.media.MediaExtractor
import android.media.MediaFormat
import android.net.Uri
import android.os.PowerManager
import com.beatofthedrum.alacdecoder.AlacBridge
import java.io.File

/**
 * Android's own alac decoders (both the software one and the hardware one on
 * MIUI) refuse almost every real file, cover art or not, so this plays alac with
 * a pure Java decoder instead: the platform extractor demuxes the track and
 * [AlacBridge] turns each packet into 16 bit PCM, which goes straight into an
 * AudioTrack. Roughly 90x realtime on a Xiaomi 14, so it keeps up easily.
 *
 * Migrated unchanged from the Compose build on purpose: the decoder logic is
 * verified working and must not drift during the Flutter migration.
 */
class AlacPlayer(private val app: Context) {
    var onProgress: ((elapsedMs: Int, totalMs: Int) -> Unit)? = null
    var onEnd: (() -> Unit)? = null
    var onFail: ((message: String) -> Unit)? = null
    var onPlaying: ((Boolean) -> Unit)? = null

    @Volatile
    private var track: AudioTrack? = null

    @Volatile
    private var playingNow = false

    @Volatile
    private var paused = false

    @Volatile
    private var running = false

    /** Bumped on every open/stop so a leftover thread can never act on a newer song. */
    @Volatile
    private var gen = 0

    @Volatile
    private var pendingSeek = -1

    @Volatile
    private var baseMs = 0

    @Volatile
    private var totalMs = 0

    private var thread: Thread? = null
    private val lock = Object()
    private var focus: AudioFocusRequest? = null
    private var wake: PowerManager.WakeLock? = null

    /** Request headers for a url source; null for a file on this device. */
    @Volatile
    private var headers: Map<String, String>? = null

    val playing: Boolean get() = playingNow

    val positionMs: Int
        get() {
            val at = track ?: return baseMs
            val frames = runCatching { at.playbackHeadPosition.toLong() }.getOrDefault(0L)
            val ms = baseMs + ((frames * 1000) / sampleRate.coerceAtLeast(1)).toInt()
            return ms.coerceIn(0, if (totalMs > 0) totalMs else Int.MAX_VALUE)
        }

    val durationMs: Int get() = totalMs

    private var sampleRate = 44100

    fun open(
        uri: Uri,
        startMs: Int = 0,
        autoplay: Boolean = true,
        headers: Map<String, String>? = null,
    ) {
        stop()
        running = true
        this.headers = headers
        val mine = ++gen
        paused = !autoplay
        baseMs = startMs
        requestFocus()
        thread = Thread({ runLoop(uri, startMs, mine) }, "mygo-alac").apply {
            priority = Thread.NORM_PRIORITY + 1
            start()
        }
    }

    fun play() {
        paused = false
        playingNow = true
        track?.play()
        onPlaying?.invoke(true)
        wakeLock(true)
    }

    fun pause() {
        paused = true
        playingNow = false
        runCatching { track?.pause() }
        onPlaying?.invoke(false)
        wakeLock(false)
    }

    fun seekTo(ms: Int) {
        if (!running) return
        pendingSeek = ms.coerceAtLeast(0)
        synchronized(lock) { lock.notifyAll() }
    }

    fun stop() {
        gen++
        running = false
        pendingSeek = -1
        headers = null
        paused = true
        synchronized(lock) { lock.notifyAll() }
        thread?.let { t ->
            runCatching { t.join(1_200) }
        }
        thread = null
        releaseTrack()
        playingNow = false
        abandonFocus()
        wakeLock(false)
    }

    fun release() {
        stop()
        onProgress = null
        onEnd = null
        onFail = null
        onPlaying = null
    }

    // ------------------------------------------------------------------ core --

    /** Plays from [startMs]; returns a new position when the caller asked to seek, or -1 at the end. */
    private fun runLoop(uri: Uri, startMs: Int, mine: Int) {
        val sourceHeaders = headers
        var at = startMs
        while (gen == mine && running) {
            val next = playFrom(uri, at, mine, sourceHeaders)
            if (next < 0) return
            at = next
            baseMs = at
        }
    }

    private fun playFrom(
        uri: Uri,
        startMs: Int,
        mine: Int,
        sourceHeaders: Map<String, String>?,
    ): Int {
        fun alive() = gen == mine && running
        val ex = MediaExtractor()
        try {
            // A url source streams through the platform extractor: the samples are
            // read as they arrive, so nothing is downloaded to disk up front.
            ex.setDataSource(app, uri, sourceHeaders)
            var index = -1
            for (i in 0 until ex.trackCount) {
                if (ex.getTrackFormat(i).getString(MediaFormat.KEY_MIME) == MIME) index = i
            }
            if (index < 0) {
                fail("这个文件里没有 alac 音轨")
                return -1
            }
            ex.selectTrack(index)
            val fmt = ex.getTrackFormat(index)
            sampleRate = fmt.getInteger(MediaFormat.KEY_SAMPLE_RATE)
            val channels = fmt.getInteger(MediaFormat.KEY_CHANNEL_COUNT).coerceIn(1, 2)
            totalMs = (fmt.getLong(MediaFormat.KEY_DURATION) / 1000).toInt()
            val cookie = fmt.getByteBuffer("csd-0")?.let { b ->
                ByteArray(b.remaining()).also { b.get(it) }
            } ?: run {
                fail("缺少 alac 参数")
                return -1
            }
            val bits = runCatching { cookie[5].toInt() and 0xff }.getOrDefault(16)
            // The decoder reads its config from byte 24 of the buffer it is handed,
            // so the cookie goes in after 24 zero bytes.
            val padded = IntArray(cookie.size + 24)
            for (i in cookie.indices) padded[i + 24] = cookie[i].toInt() and 0xff

            val bridge = AlacBridge(if (bits > 16) bits else 16, channels)
            bridge.setup(padded)

            if (!alive()) return -1
            val pcm = createTrack(channels)
            if (startMs > 0) ex.seekTo(startMs * 1000L, MediaExtractor.SEEK_TO_PREVIOUS_SYNC)
            baseMs = startMs

            val packet = ByteArray(1 shl 16)
            val out = IntArray(1 shl 16)
            val shorts = ShortArray(1 shl 16)
            val buffer = java.nio.ByteBuffer.wrap(packet)
            val shift = (bits - 16).coerceAtLeast(0)

            if (!paused) {
                pcm.play()
                playingNow = true
                onPlaying?.invoke(true)
                wakeLock(true)
            }

            var written = 0L
            while (alive()) {
                if (pendingSeek >= 0) {
                    val target = pendingSeek
                    pendingSeek = -1
                    return target
                }
                if (paused) {
                    waitWhilePaused(mine)
                    continue
                }
                val size = ex.readSampleData(buffer, 0)
                if (size < 0) break
                buffer.position(0)
                val bytes = bridge.decode(packet, out)
                if (bytes <= 0) break
                val frames = bytes / (channels * 2)
                val count = (frames * channels).coerceAtMost(shorts.size)
                if (shift == 0) {
                    for (i in 0 until count) shorts[i] = out[i].toShort()
                } else {
                    for (i in 0 until count) shorts[i] = (out[i] shr shift).toShort()
                }
                var done = 0
                while (done < count && alive()) {
                    val n = pcm.write(shorts, done, count - done, AudioTrack.WRITE_BLOCKING)
                    if (n <= 0) break
                    done += n
                }
                written += frames
                callProgress()
                ex.advance()
            }

            // Let what is already queued play out before handing over to the next track.
            runCatching { pcm.stop() }
            val until = System.currentTimeMillis() + 3_000
            while (alive() && pendingSeek < 0 && System.currentTimeMillis() < until) {
                if (pcm.playbackHeadPosition.toLong() >= written - framesPerBuffer(channels)) break
                Thread.sleep(40)
            }
            if (alive() && pendingSeek >= 0) {
                val target = pendingSeek
                pendingSeek = -1
                return target
            }
            if (alive()) {
                playingNow = false
                onPlaying?.invoke(false)
                wakeLock(false)
                onProgress?.invoke(totalMs, totalMs)
                onEnd?.invoke()
            }
            return -1
        } catch (e: Exception) {
            if (alive()) fail("alac 解码失败：${e.message ?: e::class.java.simpleName}")
            return -1
        } finally {
            runCatching { ex.release() }
            // A newer open/stop owns the track now; only clean up our own.
            if (gen == mine) releaseTrack()
        }
    }

    private fun waitWhilePaused(mine: Int) {
        synchronized(lock) {
            while (paused && gen == mine && running && pendingSeek < 0) {
                lock.wait(300)
            }
        }
    }

    private fun createTrack(channels: Int): AudioTrack {
        val mask = if (channels == 1) AudioFormat.CHANNEL_OUT_MONO else AudioFormat.CHANNEL_OUT_STEREO
        val min = AudioTrack.getMinBufferSize(
            sampleRate, mask, AudioFormat.ENCODING_PCM_16BIT,
        ).coerceAtLeast(1)
        val want = sampleRate / 2 * channels * 2
        val size = maxOf(min, want)
        val at = AudioTrack.Builder()
            .setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_MEDIA)
                    .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                    .build(),
            )
            .setAudioFormat(
                AudioFormat.Builder()
                    .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                    .setSampleRate(sampleRate)
                    .setChannelMask(mask)
                    .build(),
            )
            .setTransferMode(AudioTrack.MODE_STREAM)
            .setBufferSizeInBytes(size)
            .build()
        track = at
        return at
    }

    private fun framesPerBuffer(channels: Int): Long =
        (sampleRate / 2 * channels).toLong().coerceAtLeast(1024)

    private fun callProgress() {
        onProgress?.invoke(positionMs, totalMs)
    }

    private fun releaseTrack() {
        val at = track ?: return
        track = null
        runCatching { at.stop() }
        runCatching { at.release() }
    }

    private fun fail(message: String) {
        playingNow = false
        onPlaying?.invoke(false)
        onFail?.invoke(message)
        wakeLock(false)
        abandonFocus()
    }

    // --------------------------------------------------------------- focus --

    private fun requestFocus(): Boolean {
        val am = app.getSystemService(Context.AUDIO_SERVICE) as AudioManager
        val request = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
            .setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_MEDIA)
                    .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                    .build(),
            )
            .setOnAudioFocusChangeListener { change ->
                when (change) {
                    AudioManager.AUDIOFOCUS_LOSS,
                    AudioManager.AUDIOFOCUS_LOSS_TRANSIENT -> pause()
                    AudioManager.AUDIOFOCUS_GAIN -> if (!paused) play()
                }
            }
            .build()
        focus = request
        return am.requestAudioFocus(request) == AudioManager.AUDIOFOCUS_REQUEST_GRANTED
    }

    private fun abandonFocus() {
        val request = focus ?: return
        focus = null
        runCatching {
            val am = app.getSystemService(Context.AUDIO_SERVICE) as AudioManager
            am.abandonAudioFocusRequest(request)
        }
    }

    private fun wakeLock(on: Boolean) {
        if (on) {
            if (wake?.isHeld == true) return
            val pm = app.getSystemService(Context.POWER_SERVICE) as PowerManager
            wake = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "mygo:alac").apply {
                setReferenceCounted(false)
                runCatching { acquire(10 * 60 * 1000L) }
            }
        } else {
            runCatching { wake?.release() }
            wake = null
        }
    }

    private companion object {
        const val MIME = "audio/alac"
    }
}

/** True when the extractor finds an alac track, i.e. the phone's own decoder would fail anyway. */
fun isAlac(app: Context, uri: Uri): Boolean {
    val ex = MediaExtractor()
    return try {
        ex.setDataSource(app, uri, null)
        (0 until ex.trackCount).any {
            ex.getTrackFormat(it).getString(MediaFormat.KEY_MIME) == "audio/alac"
        }
    } catch (e: Exception) {
        false
    } finally {
        runCatching { ex.release() }
    }
}

/** Copies a decoded streamed file where the decoder expects a real file. */
fun alacCacheFile(app: Context, id: String): File =
    File(app.cacheDir, "cloud").apply { mkdirs() }.let { File(it, "$id.m4a") }
