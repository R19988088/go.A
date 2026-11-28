package dev.mygo.cloudmusic

import android.app.Application
import dev.mygo.cloudmusic.audio.Audio
import dev.mygo.cloudmusic.audio.SystemPlayback

/**
 * Owns the playback kernel and the Android media session for the whole process.
 * A FlutterActivity can be destroyed and recreated without stopping the song or
 * dropping the notification.
 */
class MyGoApplication : Application() {
    lateinit var audio: Audio
        private set

    lateinit var system: SystemPlayback
        private set

    override fun onCreate() {
        super.onCreate()
        audio = Audio(this)
        system = SystemPlayback(this, audio)
    }
}
