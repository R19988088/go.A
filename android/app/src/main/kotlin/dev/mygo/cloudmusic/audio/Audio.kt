package dev.mygo.cloudmusic.audio

import android.content.Context
import android.media.MediaPlayer
import android.net.Uri
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.datasource.DefaultHttpDataSource
import androidx.media3.datasource.cache.CacheDataSource
import androidx.media3.datasource.cache.LeastRecentlyUsedCacheEvictor
import androidx.media3.datasource.cache.SimpleCache
import androidx.media3.exoplayer.DefaultRenderersFactory
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.mediacodec.MediaCodecSelector
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory
import androidx.media3.database.StandaloneDatabaseProvider
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import java.io.File

/**
 * Playback through ExoPlayer, so every container the phone can decode plays:
 * mp3, m4a/aac, flac, ogg/opus/vorbis, wav, amr, and alac inside m4a. Network
 * streams are cached on disk by song id; local files play straight from disk.
 * ExoPlayer owns audio focus and a wake lock while it plays.
 *
 * Migrated unchanged from the Compose build — only the package moved and the
 * stream cache is capped at the Flutter plan's 256 MB.
 */
class Audio(private val app: Context) {
    private var net: ExoPlayer? = null
    private var local: ExoPlayer? = null
    private var active: ExoPlayer? = null

    /** Local files that ExoPlayer cannot configure (alac) fall back to the platform player. */
    private var platform: MediaPlayer? = null

    /** The platform player is reading a url, not a file: its failures mean the codec refused the stream. */
    private var platformIsStream = false

    /** Alac runs on our own Java decoder, which no platform codec could replace. */
    private var alac: AlacPlayer? = null
    private var alacOn = false
    private var localUri: Uri? = null
    private var ticker: Job? = null
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    var onProgress: ((elapsedMs: Int, totalMs: Int) -> Unit)? = null
    var onEnd: (() -> Unit)? = null
    var onFail: ((code: Int, message: String) -> Unit)? = null

    /** Fires when focus loss or another app takes over starts or stops the stream. */
    var onPlaying: ((Boolean) -> Unit)? = null

    val playing: Boolean
        get() = platform?.isPlaying == true || active?.isPlaying == true || (alacOn && alac?.playing == true)

    /** A stream from NetEase, cached on disk under [cacheKey]. */
    fun load(url: String, cacheKey: String, headers: Map<String, String>, autoplay: Boolean = true) {
        StreamCache.use(cacheKey)
        val exo = net ?: buildNet(headers).also { net = it }
        start(exo, MediaItem.Builder().setUri(url).setMediaId(cacheKey).build(), autoplay)
    }

    /**
     * The same url, decoded by our own decoder: the platform extractor reads the
     * samples off the network as they arrive, so an alac upload starts playing
     * instead of being downloaded to disk first.
     */
    fun playStream(url: String, headers: Map<String, String>, autoplay: Boolean = true) {
        stopTicker()
        active?.stop()
        active?.clearMediaItems()
        active = null
        releasePlatform()
        localUri = null
        platformIsStream = true
        alacOn = true
        alacPlayer().open(Uri.parse(url), 0, autoplay, headers)
        if (autoplay) onPlaying?.invoke(true)
        startTicker()
    }

    /** A file on this device, no cache in between. Takes a uri or a plain path. */
    fun loadLocal(path: String, autoplay: Boolean = true) {
        val uri = when {
            path.startsWith("content://") || path.startsWith("file://") -> Uri.parse(path)
            else -> Uri.fromFile(File(path))
        }
        if (isAlac(app, uri)) {
            playAlac(uri, autoplay)
            return
        }
        localUri = uri
        start(local ?: buildLocal().also { local = it }, MediaItem.fromUri(uri), autoplay)
    }

    /**
     * Alac, through our own decoder: the phone's alac codecs reject real files,
     * including every upload in a cloud drive. Used for local picks and for
     * cloud songs already downloaded to disk.
     */
    fun playAlac(uri: Uri, autoplay: Boolean = true) {
        // Cloud uploads are usually alac, but not always: anything else plays the normal way.
        if (!isAlac(app, uri)) {
            localUri = uri
            start(local ?: buildLocal().also { local = it }, MediaItem.fromUri(uri), autoplay)
            return
        }
        stopTicker()
        // One engine at a time: the stream players must not keep sounding under this.
        active?.stop()
        active?.clearMediaItems()
        releasePlatform()
        platformIsStream = false
        alacOn = true
        localUri = uri
        alacPlayer().open(uri, 0, autoplay)
        if (autoplay) onPlaying?.invoke(true)
        startTicker()
    }

    fun playAlacFile(file: File, autoplay: Boolean = true) = playAlac(Uri.fromFile(file), autoplay)

    private fun alacPlayer(): AlacPlayer = alac ?: AlacPlayer(app).also { player ->
        player.onProgress = { at, total -> onProgress?.invoke(at, total) }
        player.onEnd = { onEnd?.invoke() }
        player.onFail = { message ->
            // -1 means "this stream cannot be decoded here", so Dart knows to
            // fetch the file and try it from disk before giving up.
            onFail?.invoke(if (platformIsStream) -1 else 0, message)
        }
        player.onPlaying = { isPlaying -> onPlaying?.invoke(isPlaying) }
        alac = player
    }

    private fun start(exo: ExoPlayer, item: MediaItem, autoplay: Boolean) {
        stopTicker()
        alacOn = false
        platformIsStream = false
        alac?.stop()
        if (active !== exo) {
            active?.stop()
        }
        releasePlatform()
        active = exo
        exo.setMediaItem(item)
        exo.prepare()
        exo.playWhenReady = autoplay
        startTicker()
    }

    fun pause() {
        // A stream can be paused while it is still preparing; the platform player
        // throws in that state, so every call is best-effort.
        platform?.let { runCatching { it.pause() } }
        active?.pause()
        if (alacOn) alac?.pause()
        if (platform != null) onPlaying?.invoke(false)
    }

    fun resume() {
        platform?.let { runCatching { it.start() } }
        active?.play()
        if (alacOn) alac?.play()
        if (platform != null) onPlaying?.invoke(true)
    }

    fun seekTo(ms: Int) {
        val at = ms.coerceAtLeast(0).toLong()
        platform?.seekTo(at.toInt())
        active?.seekTo(at)
        if (alacOn) alac?.seekTo(at.toInt())
        report()
    }

    fun stop() {
        stopTicker()
        releasePlatform()
        alacOn = false
        platformIsStream = false
        alac?.stop()
        active?.stop()
        active?.clearMediaItems()
        active = null
        localUri = null
        onPlaying?.invoke(false)
    }

    fun release() {
        stopTicker()
        releasePlatform()
        alacOn = false
        alac?.release()
        alac = null
        net?.release()
        local?.release()
        net = null
        local = null
        active = null
    }

    private fun buildNet(headers: Map<String, String>): ExoPlayer {
        val http = DefaultHttpDataSource.Factory()
            .setDefaultRequestProperties(headers)
            .setAllowCrossProtocolRedirects(true)
            .setUserAgent(headers["User-Agent"])
        return build(DefaultMediaSourceFactory(StreamCache.wrap(app, http)))
    }

    private fun buildLocal(): ExoPlayer = build(DefaultMediaSourceFactory(app))

    private fun build(sources: DefaultMediaSourceFactory): ExoPlayer {
        val exo = ExoPlayer.Builder(app)
            .setMediaSourceFactory(sources)
            .setRenderersFactory(
                DefaultRenderersFactory(app)
                    // Xiaomi's flac/alac decoders reject real files outright; when
                    // one codec fails, try the next one for the same mime before
                    // giving up. Without this a flac stream dies on the first
                    // decoder instead of falling back to the software one.
                    .setEnableDecoderFallback(true)
                    .setMediaCodecSelector(codecSelector),
            )
            .build()
        exo.setAudioAttributes(audioAttributes, /* handleAudioFocus = */ true)
        // Keeps decoding with the screen off, which needs WAKE_LOCK in the manifest.
        exo.setWakeMode(C.WAKE_MODE_NETWORK)
        exo.addListener(object : Player.Listener {
            override fun onPlaybackStateChanged(state: Int) {
                when (state) {
                    Player.STATE_ENDED -> onEnd?.invoke()
                    Player.STATE_READY -> report()
                }
            }

            override fun onPlayerError(error: PlaybackException) {
                android.util.Log.w("MyGoAudio", "player error ${error.errorCodeName} mime=${error.cause?.javaClass?.simpleName}: ${error.message}")
                // Xiaomi's alac decoder rejects the cookie ExoPlayer hands it; the
                // platform player reads it from the container itself, so retry there.
                val file = if (exo === local) localUri else null
                if (file != null) {
                    playOnPlatform(file)
                } else {
                    onFail?.invoke(error.errorCode, friendly(error))
                }
            }

            override fun onIsPlayingChanged(isPlaying: Boolean) {
                onPlaying?.invoke(isPlaying)
            }
        })
        return exo
    }

    /**
     * Hardware first for the codecs a phone does well, software first for flac
     * and alac: Xiaomi's hardware decoders for those two fail on real files
     * (alac rejects ExoPlayer's cookie, flac blows up mid-stream), while the
     * platform software decoders handle both.
     */
    private val codecSelector = MediaCodecSelector { mime, secure, tunnel ->
        val infos = MediaCodecSelector.DEFAULT.getDecoderInfos(mime, secure, tunnel)
        val softwareFirst =
            mime == MimeTypes.AUDIO_FLAC || mime == MimeTypes.AUDIO_ALAC
        infos.sortedBy { info ->
            val hw = if (info.name.contains(".hw.")) 1 else 0
            if (softwareFirst) hw else -hw
        }
    }

    private fun friendly(error: PlaybackException): String = when (error.errorCode) {
        PlaybackException.ERROR_CODE_IO_NETWORK_CONNECTION_FAILED,
        PlaybackException.ERROR_CODE_IO_NETWORK_CONNECTION_TIMEOUT -> "网络断了，重试一次"
        PlaybackException.ERROR_CODE_IO_BAD_HTTP_STATUS -> "音源拒绝访问（${error.message}）"
        PlaybackException.ERROR_CODE_DECODING_FORMAT_UNSUPPORTED -> "这个音频格式解不了"
        PlaybackException.ERROR_CODE_DECODER_INIT_FAILED -> "解码器打不开这个格式"
        PlaybackException.ERROR_CODE_PARSING_CONTAINER_UNSUPPORTED -> "这个容器格式不认识"
        else -> "播放失败：${error.errorCodeName}"
    }

    private fun report() {
        if (alacOn) {
            alac?.let { onProgress?.invoke(it.positionMs, it.durationMs) }
            return
        }
        platform?.let { mp ->
            runCatching { onProgress?.invoke(mp.currentPosition, mp.duration) }
            return
        }
        val exo = active ?: return
        val total = exo.duration.takeIf { it > 0 } ?: 0L
        onProgress?.invoke(exo.currentPosition.toInt(), total.toInt())
    }

    /**
     * The platform player, which reads the container's own configuration — the
     * one thing Xiaomi's alac decoder insists on. Given a url it streams
     * instead of downloading the file first.
     */
    private fun playOnPlatform(
        uri: Uri,
        headers: Map<String, String>? = null,
        autoplay: Boolean = true,
    ) {
        releasePlatform()
        stopTicker()
        val mp = MediaPlayer()
        platform = mp
        mp.setAudioAttributes(
            android.media.AudioAttributes.Builder()
                .setUsage(android.media.AudioAttributes.USAGE_MEDIA)
                .setContentType(android.media.AudioAttributes.CONTENT_TYPE_MUSIC)
                .build(),
        )
        mp.setOnPreparedListener {
            if (autoplay) it.start()
            onPlaying?.invoke(autoplay)
            report()
            startTicker()
        }
        mp.setOnCompletionListener {
            onPlaying?.invoke(false)
            onEnd?.invoke()
        }
        mp.setOnErrorListener { _, what, extra ->
            android.util.Log.w("MyGoAudio", "platform error $what/$extra")
            // A stream the platform player cannot take is not a network problem:
            // hand back -1 so Dart can fetch the file and decode it itself.
            if (platformIsStream) {
                onFail?.invoke(-1, "系统播放器放不了这个音源")
            } else {
                onFail?.invoke(what, "本地文件解不了（$what）")
            }
            true
        }
        try {
            // The app opens the fd and hands it over, so app-private files work too.
            if (headers != null) {
                mp.setDataSource(app, uri, headers)
            } else {
                mp.setDataSource(app, uri)
            }
        } catch (e: Exception) {
            android.util.Log.w("MyGoAudio", "platform source failed: $e")
            onFail?.invoke(if (platformIsStream) -1 else 0, "打不开这个音源")
            releasePlatform()
            return
        }
        mp.prepareAsync()
    }

    private fun releasePlatform() {
        platform?.let { mp ->
            runCatching {
                mp.reset()
                mp.release()
            }
        }
        platform = null
    }

    private fun startTicker() {
        ticker = scope.launch {
            while (isActive) {
                delay(400)
                if (playing) report()
            }
        }
    }

    private fun stopTicker() {
        ticker?.cancel()
        ticker = null
    }

    private val audioAttributes = AudioAttributes.Builder()
        .setUsage(C.USAGE_MEDIA)
        .setContentType(C.AUDIO_CONTENT_TYPE_MUSIC)
        .build()
}

/** One stream cache shared by the whole app, keyed by song id rather than url. */
private object StreamCache {
    private var cache: SimpleCache? = null

    /** The key the next data source reads from, set per load so songs never share spans. */
    @Volatile
    private var key: String = ""

    fun use(id: String) {
        key = "song-$id"
    }

    fun wrap(app: Context, upstream: DefaultHttpDataSource.Factory): CacheDataSource.Factory {
        val store = synchronized(this) {
            cache ?: SimpleCache(
                File(app.cacheDir, "streams"),
                LeastRecentlyUsedCacheEvictor(256L * 1024 * 1024),
                StandaloneDatabaseProvider(app),
            ).also { cache = it }
        }
        return CacheDataSource.Factory()
            .setCache(store)
            .setUpstreamDataSourceFactory(upstream)
            .setCacheKeyFactory { spec -> key.ifEmpty { spec.key ?: "" } }
            .setFlags(CacheDataSource.FLAG_IGNORE_CACHE_ON_ERROR)
    }
}
