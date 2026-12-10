package dev.mygo.cloudmusic

import android.Manifest
import android.content.Intent
import android.content.IntentFilter
import android.content.SharedPreferences
import android.content.pm.PackageManager
import android.net.Uri
import android.os.BatteryManager
import android.os.Build
import android.os.Bundle
import androidx.core.view.ViewCompat
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat
import dev.mygo.cloudmusic.audio.AudioBridge
import dev.mygo.cloudmusic.audio.GameSounds
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

/**
 * Hosts the Flutter engine and the few things only Android can do: receive an
 * audio file from "open with", open the document picker, hand over the old
 * Compose build's login preferences, and open the NetEase login page.
 *
 * The application id and signing key are unchanged, so on an update this
 * activity sees the same filesDir, the same `shared_prefs/mygo_session.xml` and
 * the same `files/library/<uid>.json` the Compose build left behind.
 */
class MainActivity : FlutterActivity() {
    private var platform: MethodChannel? = null
    private var audioBridge: AudioBridge? = null

    /** The game's key sound, built on first use so a normal session never pays. */
    private var gameSounds: GameSounds? = null

    /** An audio uri handed over before Dart was listening; Dart pulls this once. */
    private var pendingOpen: String? = null
    private var pendingPick: MethodChannel.Result? = null

    /** The status bar's height before it was hidden, handed to Dart. */
    private var cachedStatusBar = 44.0

    companion object {
        private const val PICK_AUDIO = 0x51
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        // Capture the launch intent before super.onCreate spins up the engine.
        pendingOpen = intent?.let { openedUri(it) }
        super.onCreate(savedInstanceState)
        // Remember the row before it goes: Dart keeps laying the pages out from
        // this inset, so taking the bar away does not move anything.
        cachedStatusBar = statusBarHeightDp()
        // The top of the app carries its own clock and one battery cell, so the
        // system strip is taken away instead of printing a second set of icons
        // over it. A swipe from the top still brings it back for a moment.
        hideSystemBars()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 0x52)
        }
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        // Anything that puts the bar back (a style call, a dialog) is undone as
        // soon as the window is ours again.
        if (hasFocus) hideSystemBars()
    }

    private fun hideSystemBars() {
        WindowCompat.setDecorFitsSystemWindows(window, false)
        WindowCompat.getInsetsController(window, window.decorView).apply {
            hide(WindowInsetsCompat.Type.statusBars())
            systemBarsBehavior =
                WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
        }
    }

    /** `status_bar_height` is the number the system itself used, in dp. */
    private fun statusBarHeightDp(): Double {
        val res = resources
        val id = res.getIdentifier("status_bar_height", "dimen", "android")
        val px = if (id > 0) res.getDimensionPixelSize(id) else 0
        val density = res.displayMetrics.density.toDouble()
        if (px > 0) return px.toDouble() / density
        val insets = ViewCompat.getRootWindowInsets(window.decorView)
        val top = insets?.getInsets(WindowInsetsCompat.Type.statusBars())?.top ?: 0
        return if (top > 0) top.toDouble() / density else 44.0
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        val app = application as MyGoApplication
        val bridge = AudioBridge(app.audio, app.system)
        audioBridge = bridge
        MethodChannel(messenger, "dev.mygo.cloudmusic/audio").setMethodCallHandler(bridge)
        EventChannel(messenger, "dev.mygo.cloudmusic/audio/events").setStreamHandler(bridge)

        val channel = MethodChannel(messenger, "dev.mygo.cloudmusic/platform")
        platform = channel
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "initialPath" -> {
                    result.success(pendingOpen)
                    pendingOpen = null
                }

                "paths" -> result.success(
                    mapOf(
                        "files" to filesDir.absolutePath,
                        "cache" to cacheDir.absolutePath,
                    )
                )

                "clearLegacySession" -> {
                    getSharedPreferences("mygo_session", MODE_PRIVATE)
                        .edit()
                        .clear()
                        .apply()
                    result.success(null)
                }

                "pickAudio" -> {
                    if (pendingPick != null) {
                        result.error("busy", "a picker is already open", null)
                        return@setMethodCallHandler
                    }
                    pendingPick = result
                    // Same types the Compose picker asked for: audio, plus m4a
                    // containers some file managers report as application/mp4.
                    val document = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = "*/*"
                        putExtra(
                            Intent.EXTRA_MIME_TYPES,
                            arrayOf("audio/*", "video/mp4", "application/mp4"),
                        )
                    }
                    try {
                        @Suppress("DEPRECATION")
                        startActivityForResult(document, PICK_AUDIO)
                    } catch (error: Exception) {
                        pendingPick = null
                        result.error("no-picker", error.message, null)
                    }
                }

                "openUrl" -> {
                    val url = call.argument<String>("url")
                    if (url.isNullOrEmpty()) {
                        result.error("bad-args", "url missing", null)
                        return@setMethodCallHandler
                    }
                    val ok = runCatching {
                        startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)))
                    }.isSuccess
                    if (ok) result.success(null) else result.error("no-browser", "no activity for the link", null)
                }

                "prepareTapSound" -> {
                    if (gameSounds == null) gameSounds = GameSounds(this)
                    result.success(null)
                }

                "tapSound" -> {
                    if (gameSounds == null) gameSounds = GameSounds(this)
                    gameSounds?.play()
                    result.success(null)
                }

                "analyzeOnsets" -> {
                    // The game asks for the song's attacks once per track and
                    // keeps them on disk, so a decode here happens rarely and
                    // never on the frame thread.
                    val source = call.argument<String>("source")
                    if (source.isNullOrEmpty()) {
                        result.error("bad-args", "source missing", null)
                        return@setMethodCallHandler
                    }
                    val headers = call.argument<Map<String, String>>("headers") ?: emptyMap()
                    val maxMs = call.argument<Number>("maxMs")?.toInt() ?: 240_000
                    Thread {
                        val read = try {
                            dev.mygo.cloudmusic.audio.Onsets.analyze(
                                applicationContext,
                                source,
                                headers,
                                maxMs,
                            )
                        } catch (e: Throwable) {
                            android.util.Log.w("MyGoOnsets", "analyze threw: $e")
                            emptyMap<String, Any>()
                        }
                        runOnUiThread { result.success(read) }
                    }.start()
                }

                "legacySession" -> result.success(legacySession())

                "statusBarHeight" -> result.success(cachedStatusBar)

                "battery" -> {
                    // Polled once a minute by the strip; the sticky broadcast
                    // carries the current charge without registering anything.
                    val status = registerReceiver(
                        null,
                        IntentFilter(Intent.ACTION_BATTERY_CHANGED),
                    )
                    val level = status?.getIntExtra(BatteryManager.EXTRA_LEVEL, -1) ?: -1
                    val scale = status?.getIntExtra(BatteryManager.EXTRA_SCALE, 100) ?: 100
                    val state = status?.getIntExtra(BatteryManager.EXTRA_STATUS, -1) ?: -1
                    val charging = state == BatteryManager.BATTERY_STATUS_CHARGING ||
                        state == BatteryManager.BATTERY_STATUS_FULL
                    result.success(
                        mapOf(
                            "level" to if (level >= 0 && scale > 0) level * 100 / scale else -1,
                            "charging" to charging,
                        )
                    )
                }

                "legacyQuality" -> {
                    val prefs = getSharedPreferences("mygo_settings", MODE_PRIVATE)
                    result.success(prefs.getString("quality", null))
                }

                else -> result.notImplemented()
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val path = openedUri(intent) ?: return
        val channel = platform
        if (channel == null) {
            pendingOpen = path
        } else {
            channel.invokeMethod("openFile", path)
        }
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != PICK_AUDIO) return
        pendingPick?.success(data?.data?.toString())
        pendingPick = null
    }

    /** "打开方式" from a file manager hands us an audio uri; play it as it arrives. */
    private fun openedUri(intent: Intent): String? {
        if (intent.action != Intent.ACTION_VIEW) return null
        val uri = intent.data ?: return null
        val kind = intent.type ?: contentResolver.getType(uri) ?: return null
        return if (kind.startsWith("audio/") || kind == "application/mp4") uri.toString() else null
    }

    /**
     * The Compose build kept its session in SharedPreferences("mygo_session").
     * Flutter gets its own store, but the first launch reads this file so an
     * update does not ask the user to scan the QR code again.
     */
    private fun legacySession(): Map<String, Any?>? {
        val prefs: SharedPreferences = getSharedPreferences("mygo_session", MODE_PRIVATE)
        val name = prefs.getString("name", null) ?: return null
        return mapOf(
            "cookie" to prefs.getString("cookie", "").orEmpty(),
            "uid" to prefs.getLong("uid", 0L),
            "name" to name,
            "avatar" to prefs.getString("avatar", "").orEmpty(),
        )
    }

    override fun onDestroy() {
        audioBridge?.release()
        audioBridge = null
        platform = null
        super.onDestroy()
    }
}
