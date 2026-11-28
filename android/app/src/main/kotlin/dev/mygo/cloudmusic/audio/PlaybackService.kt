package dev.mygo.cloudmusic.audio

import android.app.Service
import android.content.Context
import android.content.Intent
import android.os.IBinder
import androidx.core.content.ContextCompat
import dev.mygo.cloudmusic.MyGoApplication

/**
 * Keeps the MediaSession and its notification alive while the app is in the
 * background. The audio itself lives in [MyGoApplication], so recreating the
 * Flutter activity never tears down a playing song.
 */
class PlaybackService : Service() {
    companion object {
        fun start(context: Context) {
            val intent = Intent(context, PlaybackService::class.java)
                .setAction(SystemPlayback.ACTION_START)
            ContextCompat.startForegroundService(context, intent)
        }

        fun stop(context: Context) {
            context.stopService(Intent(context, PlaybackService::class.java))
        }
    }

    private val system: SystemPlayback
        get() = (application as MyGoApplication).system

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val action = intent?.action ?: SystemPlayback.ACTION_START
        if (action == SystemPlayback.ACTION_STOP) {
            system.stopPlayback()
            return START_NOT_STICKY
        }
        system.serviceStarted()
        system.onAction(action)
        startForeground(SystemPlayback.NOTIFICATION_ID, system.buildNotification())
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        system.serviceStopped()
        stopForeground(STOP_FOREGROUND_REMOVE)
        super.onDestroy()
    }
}
