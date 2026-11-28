package dev.mygo.cloudmusic.audio

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.support.v4.media.MediaMetadataCompat
import android.support.v4.media.session.MediaSessionCompat
import android.support.v4.media.session.PlaybackStateCompat
import androidx.core.app.NotificationCompat
import androidx.media.app.NotificationCompat.MediaStyle
import dev.mygo.cloudmusic.MainActivity
import dev.mygo.cloudmusic.R
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.net.URL

/**
 * Android's system playback surface: one MediaSessionCompat shared by the
 * notification, lock screen, Bluetooth/headset buttons and Android's media
 * output picker. It reads audio state from [Audio], but never owns the queue;
 * next/previous go back to Dart through [onCommand], where the queue lives.
 */
class SystemPlayback(
    private val app: Context,
    private val audio: Audio,
) {
    companion object {
        const val NOTIFICATION_ID = 1001
        const val CHANNEL_ID = "mygo_playback"

        const val ACTION_START = "dev.mygo.cloudmusic.START"
        const val ACTION_TOGGLE = "dev.mygo.cloudmusic.TOGGLE"
        const val ACTION_PLAY = "dev.mygo.cloudmusic.PLAY"
        const val ACTION_PAUSE = "dev.mygo.cloudmusic.PAUSE"
        const val ACTION_NEXT = "dev.mygo.cloudmusic.NEXT"
        const val ACTION_PREVIOUS = "dev.mygo.cloudmusic.PREVIOUS"
        const val ACTION_STOP = "dev.mygo.cloudmusic.STOP"
    }

    /** Dart attaches this while its engine is alive to service next/previous. */
    var onCommand: ((String) -> Unit)? = null

    private val main = Handler(Looper.getMainLooper())
    private val manager = app.getSystemService(NotificationManager::class.java)
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    private var title = "MyGo 云音乐"
    private var artist = ""
    private var album = ""
    private var cover: String? = null
    private var artworkUrl: String? = null
    private var artwork: Bitmap? = null
    private var durationMs = 0
    private var positionMs = 0
    private var playing = false
    private var serviceRunning = false
    private var lastStateAt = 0L

    private val session: MediaSessionCompat = MediaSessionCompat(app, "MyGo")

    init {
        session.setFlags(
            MediaSessionCompat.FLAG_HANDLES_MEDIA_BUTTONS or
                MediaSessionCompat.FLAG_HANDLES_TRANSPORT_CONTROLS,
        )
        session.setCallback(
            object : MediaSessionCompat.Callback() {
                override fun onPlay() {
                    session.isActive = true
                    audio.resume()
                }

                override fun onPause() {
                    audio.pause()
                }

                override fun onSkipToNext() {
                    onCommand?.invoke("next")
                }

                override fun onSkipToPrevious() {
                    onCommand?.invoke("previous")
                }

                override fun onSeekTo(pos: Long) {
                    positionMs = pos.coerceAtLeast(0).toInt()
                    audio.seekTo(positionMs)
                    publishState(
                        if (playing) PlaybackStateCompat.STATE_PLAYING
                        else PlaybackStateCompat.STATE_PAUSED,
                    )
                }

                override fun onStop() {
                    stopPlayback()
                }
            },
            main,
        )
        session.isActive = true
        createChannel()
        publishMetadata()
        publishState(PlaybackStateCompat.STATE_PAUSED)
    }

    init {
        createChannel()
        publishMetadata()
        publishState(PlaybackStateCompat.STATE_PAUSED)
    }

    // ------------------------------------------------------------- metadata --

    fun setMetadata(
        title: String,
        artist: String,
        album: String?,
        cover: String?,
        durationMs: Int,
    ) {
        this.title = title.ifBlank { "MyGo 云音乐" }
        this.artist = artist
        this.album = album.orEmpty()
        this.cover = cover
        if (durationMs > 0) this.durationMs = durationMs
        publishMetadata()
        loadArtwork(cover)
        post()
    }

    /** The progress tick keeps the session's seek position current. */
    fun onProgress(positionMs: Int, durationMs: Int) {
        this.positionMs = positionMs
        if (durationMs > 0) this.durationMs = durationMs
        val now = SystemClock.elapsedRealtime()
        if (playing && now - lastStateAt > 900) {
            lastStateAt = now
            publishState(PlaybackStateCompat.STATE_PLAYING)
        }
    }

    fun onPlaying(value: Boolean) {
        playing = value
        if (value) {
            session.isActive = true
            PlaybackService.start(app)
        }
        publishState(
            if (value) PlaybackStateCompat.STATE_PLAYING
            else PlaybackStateCompat.STATE_PAUSED,
        )
        post()
    }

    fun onEnded() {
        playing = false
        positionMs = 0
        publishState(PlaybackStateCompat.STATE_PAUSED)
        post()
    }

    // --------------------------------------------------------------- actions --

    fun onAction(action: String) {
        when (action) {
            ACTION_TOGGLE -> if (audio.playing) audio.pause() else audio.resume()
            ACTION_PLAY -> audio.resume()
            ACTION_PAUSE -> audio.pause()
            ACTION_NEXT -> onCommand?.invoke("next")
            ACTION_PREVIOUS -> onCommand?.invoke("previous")
            ACTION_STOP -> stopPlayback()
        }
    }

    fun stopPlayback() {
        audio.stop()
        playing = false
        positionMs = 0
        session.isActive = false
        manager.cancel(NOTIFICATION_ID)
        PlaybackService.stop(app)
    }

    fun serviceStarted() {
        serviceRunning = true
        session.isActive = true
        post()
    }

    fun serviceStopped() {
        serviceRunning = false
    }

    // ----------------------------------------------------------- notification --

    fun buildNotification(): Notification {
        val content = PendingIntent.getActivity(
            app,
            0,
            Intent(app, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val style = MediaStyle()
            .setMediaSession(session.sessionToken)
            .setShowActionsInCompactView(0, 1, 2)

        val builder = NotificationCompat.Builder(app, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_music)
            .setContentTitle(title)
            .setContentText(artist)
            .setSubText(album.takeIf { it.isNotBlank() })
            .setContentIntent(content)
            .setDeleteIntent(serviceIntent(ACTION_STOP))
            .setCategory(NotificationCompat.CATEGORY_TRANSPORT)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setOnlyAlertOnce(true)
            .setShowWhen(false)
            .setOngoing(serviceRunning)
            .setStyle(style)
            .addAction(
                R.drawable.ic_media_previous,
                "上一首",
                serviceIntent(ACTION_PREVIOUS),
            )
            .addAction(
                if (playing) R.drawable.ic_media_pause else R.drawable.ic_media_play,
                if (playing) "暂停" else "播放",
                serviceIntent(if (playing) ACTION_PAUSE else ACTION_PLAY),
            )
            .addAction(
                R.drawable.ic_media_next,
                "下一首",
                serviceIntent(ACTION_NEXT),
            )
        artwork?.let { builder.setLargeIcon(it) }
        return builder.build()
    }

    private fun post() {
        if (!serviceRunning && !playing) return
        runCatching { manager.notify(NOTIFICATION_ID, buildNotification()) }
    }

    private fun serviceIntent(action: String): PendingIntent = PendingIntent.getForegroundService(
        app,
        action.hashCode(),
        Intent(app, PlaybackService::class.java).setAction(action),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    // --------------------------------------------------------------- session --

    private fun publishMetadata() {
        val builder = MediaMetadataCompat.Builder()
            .putString(MediaMetadataCompat.METADATA_KEY_TITLE, title)
            .putString(MediaMetadataCompat.METADATA_KEY_DISPLAY_TITLE, title)
            .putString(MediaMetadataCompat.METADATA_KEY_ARTIST, artist)
            .putString(MediaMetadataCompat.METADATA_KEY_DISPLAY_SUBTITLE, artist)
            .putString(MediaMetadataCompat.METADATA_KEY_ALBUM, album)
            .putLong(MediaMetadataCompat.METADATA_KEY_DURATION, durationMs.toLong())
        cover?.takeIf { it.isNotBlank() }?.let {
            builder.putString(MediaMetadataCompat.METADATA_KEY_ART_URI, it)
            builder.putString(MediaMetadataCompat.METADATA_KEY_DISPLAY_ICON_URI, it)
        }
        artwork?.let {
            builder.putBitmap(MediaMetadataCompat.METADATA_KEY_ART, it)
            builder.putBitmap(MediaMetadataCompat.METADATA_KEY_DISPLAY_ICON, it)
        }
        session.setMetadata(builder.build())
    }

    private fun publishState(state: Int) {
        val speed = if (state == PlaybackStateCompat.STATE_PLAYING) 1f else 0f
        val actions = PlaybackStateCompat.ACTION_PLAY or
            PlaybackStateCompat.ACTION_PAUSE or
            PlaybackStateCompat.ACTION_PLAY_PAUSE or
            PlaybackStateCompat.ACTION_SEEK_TO or
            PlaybackStateCompat.ACTION_SKIP_TO_NEXT or
            PlaybackStateCompat.ACTION_SKIP_TO_PREVIOUS or
            PlaybackStateCompat.ACTION_STOP
        val stateBuilder = PlaybackStateCompat.Builder()
            .setActions(actions)
            .setState(
                state,
                positionMs.toLong(),
                speed,
                SystemClock.elapsedRealtime(),
            )
        if (durationMs > 0) stateBuilder.setBufferedPosition(durationMs.toLong())
        session.setPlaybackState(stateBuilder.build())
    }

    private fun createChannel() {
        val channel = NotificationChannel(
            CHANNEL_ID,
            "播放控制",
            NotificationManager.IMPORTANCE_LOW,
        ).apply {
            description = "播放条、锁屏与耳机按钮"
            setShowBadge(false)
            lockscreenVisibility = Notification.VISIBILITY_PUBLIC
        }
        manager.createNotificationChannel(channel)
    }

    private fun loadArtwork(url: String?) {
        val cover = url?.takeIf { it.startsWith("http") }
        if (cover == artworkUrl) {
            return
        }
        artworkUrl = cover
        artwork = null
        if (cover == null) {
            publishMetadata()
            post()
            return
        }
        scope.launch {
            val bitmap = withContext(Dispatchers.IO) {
                runCatching {
                    val connection = URL(cover).openConnection()
                    connection.connectTimeout = 5000
                    connection.readTimeout = 5000
                    connection.setRequestProperty("User-Agent", "MyGo/0.1")
                    connection.getInputStream().use(BitmapFactory::decodeStream)
                }.getOrNull()
            }
            if (artworkUrl != cover) return@launch
            artwork = bitmap
            publishMetadata()
            post()
        }
    }
}
