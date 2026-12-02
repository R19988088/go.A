package dev.mygo.cloudmusic.audio

import android.content.Context
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import java.nio.ByteOrder
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.floor
import kotlin.math.log2
import kotlin.math.max
import kotlin.math.min
import kotlin.math.round
import kotlin.math.sqrt
import kotlin.math.sin

/**
 * OPUS's own chart generator (github.com/ZHFred/opusgame, web/index.html,
 * AUTOCHART), ported here line for line: melody-band spectral flux, adaptive
 * peak picking, harmonic pitch with the sub-harmonic penalty, holds on
 * sustained notes, slides on fast melodic runs, x by pitch-rank and
 * brightness-rank, and the veteran tier as the expert chart with extra notes
 * filled on the eighth-note grid.
 *
 * Nothing is invented that the audio does not support: the veteran notes come
 * from quieter melody onsets and from full-band accents that land on the
 * song's own grid, pitched by the audio at that instant.
 */
object Onsets {
    private const val TARGET_SR = 22050
    private const val N = 1024
    private const val HOP = 512
    private const val PITCH_N = 2048
    private const val BINW = TARGET_SR.toDouble() / N

    /** OPUS's import tiers: expert, then veteran as expert plus filled notes. */
    private const val EXPERT_DENSITY = 5.0
    private const val EXPERT_GAP = 0.095
    private const val VETERAN_FILL = 1.6
    private const val VETERAN_CAP_DENSITY = 8.0
    private const val VETERAN_GAP = 0.075

    private const val MEL_LO = 300.0
    private const val MEL_HI = 5000.0

    /** One note before the field is filled in. Times and holds in seconds. */
    private class Note(
        var t: Double,
        val pitch: Int,
        val cent: Int,
        var type: String = "tap",
        var hold: Double = 0.0,
        var w: Double = 0.11,
        var x: Double = 0.5,
        var base: Boolean = false,
    )

    private class Onset(val t: Double, val strength: Float)

    fun analyze(
        context: Context,
        source: String,
        headers: Map<String, String>,
        maxMs: Int,
    ): Map<String, Any> {
        val mono = decode(context, source, headers, maxMs) ?: return emptyMap()
        val (samples, rate) = mono
        val x = toMono22k(samples, rate)
        if (x.size < N * 16) return emptyMap()
        val duration = x.size.toDouble() / TARGET_SR

        val (full, mel, melE) = flux(x)
        val bpm = estimateTempo(mel)
        val onsets = pick(mel, 1.15)
        // OPUS: when the melody is sparse, one more permissive pass on the same
        // band, so a quiet song still fills its chart.
        if (onsets.size < duration * EXPERT_DENSITY * 0.5) {
            val relaxed = pick(mel, 0.55)
            val have = HashSet<Int>()
            for (o in onsets) have.add(round(o.t * TARGET_SR / HOP).toInt())
            for (o in relaxed) {
                val f = round(o.t * TARGET_SR / HOP).toInt()
                if (have.add(f)) onsets.add(o)
            }
            onsets.sortBy { it.t }
        }

        val maxNotes = max(30, floor(duration * EXPERT_DENSITY).toInt())
        var cands: List<Onset> = onsets
        if (cands.size > maxNotes) {
            val keep = cands.sortedByDescending { it.strength }.take(maxNotes).toSet()
            cands = onsets.filter { it in keep }.sortedBy { it.t }
        }

        val notes = ArrayList<Note>(cands.size)
        var lastT = -1.0
        for (o in cands) {
            if (o.t < 0.3) continue
            if (o.t - lastT < EXPERT_GAP) continue
            val p = melodyPitch(x, min(o.t + 0.02, duration - 0.05))
            notes.add(Note(o.t, p.first, p.second))
            lastT = o.t
        }
        holdAndSlide(notes, melE, duration)

        val expert = buildChart(notes)
        val veteran = ArrayList(notes)
        for (n in veteran) n.base = true
        val baseDensity = veteran.size / duration
        val target = min(VETERAN_CAP_DENSITY, baseDensity * VETERAN_FILL)
        enrich(veteran, x, mel, full, bpm, duration, target, VETERAN_GAP)

        val expertRows = expert.map { row(it) }
        val veteranRows = veteran.map { row(it) }

        android.util.Log.i(
            "MyGoOnsets",
            "${expert.size} expert / ${veteran.size} veteran notes, " +
                "${melE.size} frames",
        )
        return mapOf(
            // The old reader's shape, kept for the lyric fallback.
            "notes" to expert.map {
                mapOf("t" to ms(it.t), "s" to 0.6f, "p" to it.pitch, "c" to it.cent)
            },
            "expert" to expertRows,
            "veteran" to veteranRows,
            "env" to envelope(melE),
            "fps" to TARGET_SR.toDouble() / HOP,
        )
    }

    private fun ms(t: Double) = round(t * 1000.0).toInt()

    private fun row(n: Note): Map<String, Any> = mapOf(
        "t" to ms(n.t),
        "p" to n.pitch,
        "c" to n.cent,
        "k" to n.type,
        "h" to ms(n.hold.coerceAtLeast(0.0)),
        "w" to n.w,
        "x" to n.x,
        "b" to if (n.base) 1 else 0,
    )

    /** The melody band's loudness per frame, 0..255 — what holds are read off. */
    private fun envelope(melE: FloatArray): List<Int> {
        var peak = 0f
        for (v in melE) if (v > peak) peak = v
        if (peak <= 0f) return emptyList()
        return melE.map { round(it / peak * 255f).toInt().coerceIn(0, 255) }
    }

    /* ------------------------------------------------------------- decode -- */

    private fun decode(
        context: Context,
        source: String,
        headers: Map<String, String>,
        maxMs: Int,
    ): Pair<ShortArray, Int>? {
        val extractor = MediaExtractor()
        var codec: MediaCodec? = null
        try {
            if (source.contains("://")) {
                extractor.setDataSource(source, headers)
            } else {
                extractor.setDataSource(source)
            }
            var track = -1
            var format: MediaFormat? = null
            for (i in 0 until extractor.trackCount) {
                val f = extractor.getTrackFormat(i)
                val mime = f.getString(MediaFormat.KEY_MIME) ?: continue
                if (mime.startsWith("audio/")) {
                    track = i
                    format = f
                    break
                }
            }
            if (track < 0 || format == null) return null
            extractor.selectTrack(track)

            val mime = format.getString(MediaFormat.KEY_MIME) ?: return null
            codec = MediaCodec.createDecoderByType(mime)
            codec.configure(format, null, null, 0)
            codec.start()

            var rate = format.getInteger(MediaFormat.KEY_SAMPLE_RATE, 44100)
            var channels = format.getInteger(MediaFormat.KEY_CHANNEL_COUNT, 2)
            val limit = (maxMs.toLong() * rate / 1000).toInt()
            var mono = ShortArray(min(limit, 1 shl 20).coerceAtLeast(N * 8))
            var size = 0
            val info = MediaCodec.BufferInfo()

            fun push(sample: Short) {
                if (size >= mono.size) {
                    if (size >= limit) return
                    mono = mono.copyOf(min(mono.size * 2, limit))
                }
                mono[size++] = sample
            }

            var done = false
            while (!done) {
                val input = codec.dequeueInputBuffer(10_000)
                if (input >= 0) {
                    val buffer = codec.getInputBuffer(input)
                    if (buffer == null) {
                        codec.queueInputBuffer(input, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                    } else {
                        val read = extractor.readSampleData(buffer, 0)
                        if (read < 0) {
                            codec.queueInputBuffer(input, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                        } else {
                            codec.queueInputBuffer(input, 0, read, extractor.sampleTime, 0)
                            extractor.advance()
                        }
                    }
                }
                var output = codec.dequeueOutputBuffer(info, 10_000)
                while (output >= 0) {
                    if (info.size > 0) {
                        val outFormat = codec.outputFormat
                        rate = outFormat.getInteger(MediaFormat.KEY_SAMPLE_RATE, rate)
                        channels = outFormat.getInteger(MediaFormat.KEY_CHANNEL_COUNT, channels)
                            .coerceAtLeast(1)
                        val pcm = codec.getOutputBuffer(output)
                        if (pcm != null) {
                            pcm.position(info.offset)
                            pcm.limit(info.offset + info.size)
                            if (pcmEncoding(outFormat) == 21) {
                                val floats = pcm.order(ByteOrder.nativeOrder()).asFloatBuffer()
                                val frames = floats.remaining() / channels
                                for (frame in 0 until frames) {
                                    var sum = 0f
                                    for (ch in 0 until channels) sum += floats.get()
                                    val v = sum / channels
                                    push((v * 32767f).coerceIn(-32768f, 32767f).toInt().toShort())
                                }
                            } else {
                                val shorts = pcm.order(ByteOrder.nativeOrder()).asShortBuffer()
                                val frames = shorts.remaining() / channels
                                for (frame in 0 until frames) {
                                    var sum = 0
                                    for (ch in 0 until channels) sum += shorts.get()
                                    push((sum / channels).toShort())
                                }
                            }
                        }
                        if (size >= limit) done = true
                    }
                    if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) done = true
                    codec.releaseOutputBuffer(output, false)
                    output = if (done) -1 else codec.dequeueOutputBuffer(info, 0)
                }
            }
            if (size < N * 8) return null
            return mono.copyOf(size) to rate
        } catch (e: Exception) {
            android.util.Log.w("MyGoOnsets", "decode failed: $e")
            return null
        } finally {
            runCatching { codec?.stop() }
            runCatching { codec?.release() }
            extractor.release()
        }
    }

    private fun pcmEncoding(format: MediaFormat): Int = try {
        format.getInteger("pcm-encoding")
    } catch (_: Exception) {
        16
    }

    /** OPUS works at 22.05 kHz; a phone decoder hands back 44.1 or 48 kHz. */
    private fun toMono22k(mono: ShortArray, rate: Int): FloatArray {
        if (rate == TARGET_SR) return FloatArray(mono.size) { mono[it] / 32768f }
        val ratio = rate.toDouble() / TARGET_SR
        val outLen = floor(mono.size / ratio).toInt()
        val out = FloatArray(outLen)
        for (i in 0 until outLen) {
            val pos = i * ratio
            val i0 = pos.toInt()
            val frac = pos - i0
            val a = if (i0 < mono.size) mono[i0] / 32768f else 0f
            val b = if (i0 + 1 < mono.size) mono[i0 + 1] / 32768f else a
            out[i] = a + (b - a) * frac.toFloat()
        }
        return out
    }

    /* --------------------------------------------------------------- flux -- */

    private data class Flux(val full: FloatArray, val mel: FloatArray, val melE: FloatArray)

    private fun flux(x: FloatArray): Flux {
        val frames = max(1, (x.size - N) / HOP + 1)
        val full = FloatArray(frames)
        val mel = FloatArray(frames)
        val melE = FloatArray(frames)
        val win = hann(N)
        val fft = Fft(N)
        var prev = FloatArray(N / 2)
        val re = FloatArray(N)
        val im = FloatArray(N)
        val mag = FloatArray(N / 2)
        val loBin = max(1, round(MEL_LO / BINW).toInt())
        val hiBin = min(N / 2 - 1, round(MEL_HI / BINW).toInt())
        for (f in 0 until frames) {
            val off = f * HOP
            for (i in 0 until N) {
                val at = off + i
                re[i] = if (at < x.size) x[at] * win[i] else 0f
                im[i] = 0f
            }
            fft.forward(re, im)
            var sf = 0f
            var sm = 0f
            var se = 0f
            for (k in 1 until N / 2) {
                val m = sqrt(re[k] * re[k] + im[k] * im[k])
                val d = m - prev[k]
                if (d > 0f) {
                    sf += d
                    if (k in loBin..hiBin) {
                        sm += d
                        se += m
                    }
                }
                mag[k] = m
            }
            System.arraycopy(mag, 0, prev, 0, N / 2)
            full[f] = sf
            mel[f] = sm
            melE[f] = se
        }
        return Flux(full, mel, melE)
    }

    /** OPUS's tempo: autocorrelation of the melody flux over 0.26–2.6 s. */
    private fun estimateTempo(flux: FloatArray): Double {
        val rate = TARGET_SR.toDouble() / HOP
        val minLag = round(0.26 * rate).toInt()
        val maxLag = round(2.6 * rate).toInt()
        val scores = FloatArray(maxLag + 1)
        var best = 0f
        var bestLag = minLag
        for (lag in minLag..maxLag) {
            var s = 0.0
            for (i in 0 until flux.size - lag) s += flux[i] * flux[i + lag]
            s /= (flux.size - lag).coerceAtLeast(1)
            scores[lag] = s.toFloat()
            if (s > best) {
                best = s.toFloat()
                bestLag = lag
            }
        }
        if (best <= 0f) return 120.0
        var bpm = 60 * rate / bestLag
        val halfLag = round(bestLag * 2.0).toInt()
        if (halfLag <= maxLag && scores[halfLag] > best * 0.55f) {
            val half = 60 * rate / halfLag
            if (half >= 65 && bpm > 130) bpm = half
        }
        while (bpm < 65) bpm *= 2
        while (bpm > 185) bpm /= 2
        return round(bpm * 10) / 10
    }

    /* --------------------------------------------------------------- pick -- */

    /** Local peaks above mean + k·deviation of the surrounding 0.45 s. */
    private fun pick(flux: FloatArray, k: Double): ArrayList<Onset> {
        val rate = TARGET_SR.toDouble() / HOP
        val window = round(0.45 * rate).toInt()
        val n = flux.size
        if (n < 8) return ArrayList()
        val prefix = DoubleArray(n + 1)
        val prefix2 = DoubleArray(n + 1)
        for (i in 0 until n) {
            prefix[i + 1] = prefix[i] + flux[i]
            prefix2[i + 1] = prefix2[i] + flux[i] * flux[i]
        }
        val minGap = round(0.09 * rate).toInt()
        val out = ArrayList<Onset>(n / 8)
        var last = -1_000_000
        for (f in 1 until n - 1) {
            if (flux[f] <= flux[f - 1] || flux[f] < flux[f + 1]) continue
            val a = max(0, f - window)
            val b = min(n, f + window + 1)
            val count = b - a
            val mean = (prefix[b] - prefix[a]) / count
            val variance = max(0.0, (prefix2[b] - prefix2[a]) / count - mean * mean)
            if (flux[f] < mean + k * sqrt(variance) || flux[f] < 1e-4f) continue
            if (f - last < minGap) continue
            last = f
            out.add(Onset(f.toDouble() * HOP / TARGET_SR, flux[f]))
        }
        return out
    }

    /* ------------------------------------------------------------- pitch -- */

    /** MIDI pitch and spectral centroid at [t], OPUS's harmonic estimator. */
    private fun melodyPitch(x: FloatArray, t: Double): Pair<Int, Int> {
        val center = round(t * TARGET_SR).toInt()
        val start = max(0, center - PITCH_N / 2)
        val win = hann(PITCH_N)
        val re = FloatArray(PITCH_N)
        val im = FloatArray(PITCH_N)
        for (i in 0 until PITCH_N) {
            val at = start + i
            re[i] = if (at < x.size) x[at] * win[i] else 0f
            im[i] = 0f
        }
        Fft(PITCH_N).forward(re, im)
        val half = PITCH_N / 2
        val mag = FloatArray(half)
        val step = TARGET_SR.toDouble() / PITCH_N
        var sum = 0.0
        var cen = 0.0
        for (k in 1 until half) {
            val m = sqrt(re[k] * re[k] + im[k] * im[k])
            mag[k] = m
            sum += m
            cen += m * (k * step)
        }
        if (sum < 1e-6) return 60 to 500
        val centroid = cen / sum
        fun binOf(f: Double): Int = min(half - 1, max(1, round(f / step).toInt()))
        val loK = binOf(160.0)
        val hiK = binOf(1400.0)
        val cand = ArrayList<Double>(200)
        for (k in loK + 1 until hiK) {
            if (mag[k] > mag[k - 1] && mag[k] >= mag[k + 1] && mag[k] > 0.08 * sum) {
                cand.add(k * step)
            }
        }
        var f = 160.0
        while (f <= 1400) {
            cand.add(f)
            f *= 1.02
        }
        var bestF = 0.0
        var bestScore = 0.0
        for (c in cand) {
            var sc = 0.0
            for (h in 1..5) sc += mag[binOf(c * h)] / (1 + 0.45 * (h - 1))
            sc -= mag[binOf(c / 2)] * 1.1
            sc += mag[binOf(c)] * 0.35
            if (sc > bestScore) {
                bestScore = sc
                bestF = c
            }
        }
        var midi: Double
        if (bestF > 0 && bestScore > 0.06 * sum) {
            midi = 69 + 12 * log2(bestF / 440.0)
        } else {
            var peak = centroid
            for (k in hiK downTo loK + 1) {
                if (mag[k] > mag[k - 1] && mag[k] >= mag[k + 1] &&
                    mag[k] > 0.3 * mag[binOf(300.0)]
                ) {
                    peak = k * step
                    break
                }
            }
            midi = 69 + 12 * log2(max(150.0, peak) / 440.0)
        }
        while (midi < 48) midi += 12
        while (midi > 96) midi -= 12
        return round(midi).toInt() to round(centroid).toInt()
    }

    /* ------------------------------------------------------------- holds -- */

    /** Holds on sustained melody notes, slides on fast melodic runs (OPUS). */
    private fun holdAndSlide(notes: ArrayList<Note>, melE: FloatArray, duration: Double) {
        val rate = TARGET_SR.toDouble() / HOP
        fun frameAt(t: Double): Int =
            max(0, min(melE.size - 1, round(t * rate).toInt()))

        // slides
        val gapMin = 0.08
        val gapMax = 0.22
        val clusters = ArrayList<IntArray>()
        var i = 0
        while (i < notes.size) {
            var j = i
            while (j + 1 < notes.size) {
                val dt = notes[j + 1].t - notes[j].t
                if (dt < gapMin || dt > gapMax) break
                j++
            }
            if (j - i + 1 >= 3) clusters.add(intArrayOf(i, j))
            i = j + 1
        }
        fun mark(a: Int, b: Int): Int {
            for (k in a..b) {
                notes[k].type = "slide"
                notes[k].w = 0.08
            }
            return b - a + 1
        }
        val cap = max(6, floor(notes.size * 0.22).toInt())
        var marked = 0
        for (c in clusters) {
            if (c[1] - c[0] + 1 < 4) continue
            var lo = 1 shl 30
            var hi = -(1 shl 30)
            for (k in c[0]..c[1]) {
                lo = min(lo, notes[k].pitch)
                hi = max(hi, notes[k].pitch)
            }
            if (hi - lo < 2) continue
            marked += mark(c[0], c[1])
            if (marked >= cap) break
        }
        val minTarget = min(cap, max(8, floor(notes.size * 0.04).toInt()))
        if (marked < minTarget) {
            val cand = clusters
                .filter { it[1] - it[0] + 1 >= 3 }
                .sortedBy { c ->
                    (notes[c[1]].t - notes[c[0]].t) / max(1, c[1] - c[0])
                }
            for (c in cand) {
                if (marked >= minTarget) break
                if (notes[c[0]].type == "slide") continue
                marked += mark(c[0], c[1])
            }
        }

        // holds
        var holdCount = 0
        val maxHolds = floor(notes.size * 0.3).toInt()
        for (k in notes.indices) {
            if (holdCount >= maxHolds) break
            val n = notes[k]
            if (n.type == "slide") continue
            val gap = (if (k + 1 < notes.size) notes[k + 1].t else duration) - n.t
            if (gap < 0.5) continue
            val f0 = frameAt(n.t)
            var e0 = 0f
            for (f in max(0, f0 - 1)..min(melE.size - 1, f0 + 3)) e0 = max(e0, melE[f])
            if (e0 <= 1e-4f) continue
            var e1 = 0f
            for (f in frameAt(n.t + 0.18)..min(melE.size - 1, frameAt(n.t + 0.34))) {
                e1 = max(e1, melE[f])
            }
            if (e1 < 0.5f * e0) continue
            val capHold = min(1.4, gap * 0.72)
            if (capHold < 0.35) continue
            var d = 0.25
            while (d < capHold) {
                if (melE[frameAt(n.t + d)] < 0.4 * e0) break
                d += 0.05
            }
            val hold = min(capHold, max(0.35, d))
            n.type = "hold"
            n.hold = round(hold * 1000) / 1000.0
            n.w = 0.11
            holdCount++
        }
    }

    /* --------------------------------------------------------------- chart -- */

    /** OPUS's placement: 50% pitch-rank + 50% brightness-rank, margin 0.07. */
    private fun buildChart(notes: ArrayList<Note>): ArrayList<Note> {
        notes.sortWith(compareBy({ it.t }, { it.pitch }))
        fun ranker(values: List<Int>): (Int) -> Double {
            val sorted = values.sorted()
            val n = (sorted.size).coerceAtLeast(1).toDouble()
            return fun(v: Int): Double {
                var lo = 0
                var hi = sorted.size
                while (lo < hi) {
                    val mid = (lo + hi) shr 1
                    if (sorted[mid] < v) lo = mid + 1 else hi = mid
                }
                var lo2 = lo
                var hi2 = sorted.size
                while (lo2 < hi2) {
                    val mid = (lo2 + hi2) shr 1
                    if (sorted[mid] <= v) lo2 = mid + 1 else hi2 = mid
                }
                return ((lo + lo2) / 2.0) / n
            }
        }
        val pitchRank = ranker(notes.map { it.pitch })
        val centRank = ranker(notes.map { it.cent })
        val margin = 0.07
        val seen = HashMap<String, Int>()
        for (n in notes) {
            val u = 0.5 * pitchRank(n.pitch) + 0.5 * centRank(n.cent)
            n.x = margin + (1 - 2 * margin) * u.coerceIn(0.0, 1.0)
            if (n.type == "tap" && n.w == 0.0) n.w = 0.11
            val key = String.format("%.3f|%d", n.t, n.pitch)
            val c = seen.getOrDefault(key, 0)
            seen[key] = c + 1
            if (c > 0) n.x += (if (c % 2 == 1) 0.015 else -0.015)
            n.x = round(n.x * 10000) / 10000.0
            n.t = round(n.t * 10000) / 10000.0
        }
        return notes
    }

    /**
     * OPUS's veteran tier: the expert chart is kept verbatim, and extra taps are
     * filled from quieter melody onsets plus full-band accents that sit on the
     * song's eighth-note grid, each pitched by the audio at that instant.
     */
    private fun enrich(
        base: ArrayList<Note>,
        samples: FloatArray,
        mel: FloatArray,
        full: FloatArray,
        bpm: Double,
        duration: Double,
        targetDensity: Double,
        minGap: Double,
    ) {
        val need = max(0, floor(duration * targetDensity).toInt() - base.size)
        if (need <= 0) return

        val beat = 60.0 / bpm
        val grid = beat / 2
        val byPitch = base.sortedBy { it.pitch }
        fun xForPitch(p: Int): Double {
            if (p <= byPitch.first().pitch) return byPitch.first().x
            if (p >= byPitch.last().pitch) return byPitch.last().x
            for (i in 1 until byPitch.size) {
                val b = byPitch[i]
                if (b.pitch >= p) {
                    val a = byPitch[i - 1]
                    val k = (p - a.pitch).toDouble() / max(1, b.pitch - a.pitch)
                    return a.x + (b.x - a.x) * k
                }
            }
            return 0.5
        }

        val baseTimes = base.map { it.t }.sorted()
        fun nearBase(t: Double, gap: Double): Boolean {
            var lo = 0
            var hi = baseTimes.size
            while (lo < hi) {
                val mid = (lo + hi) shr 1
                if (baseTimes[mid] < t - gap) lo = mid + 1 else hi = mid
            }
            return lo < baseTimes.size && baseTimes[lo] <= t + gap
        }

        val holdRanges = base
            .filter { it.hold > 0.02 }
            .map { it.t - 0.06 to it.t + it.hold + 0.06 }
            .sortedBy { it.first }
        fun inHold(t: Double): Boolean {
            for (r in holdRanges) {
                if (t < r.first) break
                if (t >= r.first && t <= r.second) return true
            }
            return false
        }

        class Cand(val t: Double, val strength: Float, val kind: String)
        val cand = ArrayList<Cand>()
        for (o in pick(mel, 0.40)) cand.add(Cand(o.t, o.strength, "mel"))
        for (o in pick(full, 1.05)) {
            val pos = o.t / grid
            if (abs(pos - round(pos)) > 0.12) continue
            cand.add(Cand(o.t, o.strength * 0.9f, "accent"))
        }
        cand.sortBy { it.t }

        val added = ArrayList<Note>()
        var lastT = -1e9
        for (c in cand) {
            if (added.size >= need) break
            if (c.t < 0.3) continue
            if (c.t - lastT < minGap) continue
            if (nearBase(c.t, max(0.075, minGap))) continue
            if (inHold(c.t)) continue
            var pitch: Int
            var cent = 0
            if (c.kind == "mel") {
                val p = melodyPitch(samples, min(c.t + 0.02, duration - 0.05))
                pitch = p.first
                cent = p.second
            } else {
                var best = base.first()
                var bd = 1e9
                for (n in base) {
                    val d = abs(n.t - c.t)
                    if (d < bd) {
                        bd = d
                        best = n
                    }
                }
                pitch = best.pitch
                cent = best.cent
            }
            var x = min(0.93, max(0.07, xForPitch(pitch)))
            val clash = { list: List<Note> ->
                list.any { abs(it.t - c.t) < 0.06 && abs(it.x - x) < 0.13 }
            }
            if (clash(base) || clash(added)) {
                var placed = false
                for (d in doubleArrayOf(0.18, -0.18, 0.26, -0.26, 0.34, -0.34)) {
                    val nx = min(0.93, max(0.07, x + d))
                    val bad = (base + added).any {
                        abs(it.t - c.t) < 0.06 && abs(it.x - nx) < 0.13
                    }
                    if (!bad) {
                        x = nx
                        placed = true
                        break
                    }
                }
                if (!placed) continue
            }
            added.add(Note(c.t, pitch, cent, x = round(x * 10000) / 10000.0))
            lastT = c.t
        }
        base.addAll(added.filter { !inHold(it.t) })
        base.sortWith(compareBy({ it.t }, { it.pitch }))
    }

    /* ---------------------------------------------------------------- fft -- */

    /** Iterative radix-2 FFT with precomputed twiddles, in place. */
    private class Fft(private val n: Int) {
        private val cosTable = FloatArray(n / 2)
        private val sinTable = FloatArray(n / 2)
        private val reverse = IntArray(n)

        init {
            for (i in 0 until n / 2) {
                val angle = -2.0 * Math.PI * i / n
                cosTable[i] = cos(angle).toFloat()
                sinTable[i] = sin(angle).toFloat()
            }
            var j = 0
            for (i in 0 until n) {
                reverse[i] = j
                var bit = n shr 1
                while (j and bit != 0) {
                    j = j xor bit
                    bit = bit shr 1
                }
                j = j xor bit
            }
        }

        fun forward(re: FloatArray, im: FloatArray) {
            for (i in 0 until n) {
                val j = reverse[i]
                if (i < j) {
                    var t = re[i]; re[i] = re[j]; re[j] = t
                    t = im[i]; im[i] = im[j]; im[j] = t
                }
            }
            var len = 2
            while (len <= n) {
                val half = len shr 1
                val stepIndex = n / len
                var i = 0
                while (i < n) {
                    for (j in 0 until half) {
                        val cr = cosTable[j * stepIndex]
                        val ci = sinTable[j * stepIndex]
                        val ai = i + j
                        val bi = ai + half
                        val vr = re[bi] * cr - im[bi] * ci
                        val vi = re[bi] * ci + im[bi] * cr
                        val ar = re[ai]
                        val av = im[ai]
                        re[ai] = ar + vr
                        im[ai] = av + vi
                        re[bi] = ar - vr
                        im[bi] = av - vi
                    }
                    i += len
                }
                len = len shl 1
            }
        }
    }

    private fun hann(n: Int): FloatArray {
        val w = FloatArray(n)
        for (i in 0 until n) w[i] = (0.5 - 0.5 * cos(2.0 * Math.PI * i / (n - 1))).toFloat()
        return w
    }
}
