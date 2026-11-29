package dev.mygo.cloudmusic.audio

import android.os.Handler
import android.os.Looper
import androidx.media3.common.PlaybackException
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * The only bridge between Dart and the native playback kernel.
 *
 * Dart owns the queue, the index, the quality ladder and every piece of UI
 * state; this class only starts one source and reports what the player does,
 * exactly as the Compose PlayerState/Audio split worked. Keeping the split
 * here means a Flutter UI bug can never stall the sound.
 */
class AudioBridge(
    private val audio: Audio,
    private val system: SystemPlayback,
) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {
    private val main = Handler(Looper.getMainLooper())

    @Volatile
    private var sink: EventChannel.EventSink? = null

    init {
        audio.onProgress = { at, total ->
            system.onProgress(at, total)
            emit(mapOf("type" to "progress", "position" to at, "duration" to total))
        }
        audio.onEnd = {
            system.onEnded()
            emit(mapOf("type" to "ended"))
        }
        audio.onFail = { code, message ->
            system.onPlaying(false)
            emit(
                mapOf(
                    "type" to "error",
                    "code" to code,
                    "message" to message,
                    "undecodable" to undecodable(code),
                )
            )
        }
        audio.onPlaying = { playing ->
            system.onPlaying(playing)
            emit(mapOf("type" to "playing", "playing" to playing))
        }
        system.onCommand = { command ->
            emit(mapOf("type" to "command", "command" to command))
        }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        sink = events
    }

    override fun onCancel(arguments: Any?) {
        sink = null
    }

    private fun emit(event: Map<String, Any?>) {
        if (Looper.myLooper() == Looper.getMainLooper()) {
            sink?.success(event)
        } else {
            main.post { sink?.success(event) }
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "load" -> {
                val url = call.argument<String>("url")
                if (url == null) {
                    result.error("bad-args", "url missing", null)
                    return
                }
                val cacheKey = call.argument<String>("cacheKey") ?: ""
                @Suppress("UNCHECKED_CAST")
                val headers = call.argument<Map<String, String>>("headers") ?: emptyMap()
                val autoplay = call.argument<Boolean>("autoplay") ?: true
                audio.load(url, cacheKey, headers, autoplay)
                result.success(null)
            }

            "stream" -> {
                val url = call.argument<String>("url")
                if (url == null) {
                    result.error("bad-args", "url missing", null)
                    return
                }
                @Suppress("UNCHECKED_CAST")
                val headers = call.argument<Map<String, String>>("headers") ?: emptyMap()
                val autoplay = call.argument<Boolean>("autoplay") ?: true
                audio.playStream(url, headers, autoplay)
                result.success(null)
            }

            "loadLocal" -> {
                val uri = call.argument<String>("uri")
                if (uri == null) {
                    result.error("bad-args", "uri missing", null)
                    return
                }
                val autoplay = call.argument<Boolean>("autoplay") ?: true
                audio.loadLocal(uri, autoplay)
                result.success(null)
            }

            "playAlacFile" -> {
                val path = call.argument<String>("path")
                if (path == null) {
                    result.error("bad-args", "path missing", null)
                    return
                }
                val autoplay = call.argument<Boolean>("autoplay") ?: true
                audio.playAlacFile(java.io.File(path), autoplay)
                result.success(null)
            }

            "setMetadata" -> {
                system.setMetadata(
                    title = call.argument<String>("title").orEmpty(),
                    artist = call.argument<String>("artist").orEmpty(),
                    album = call.argument<String>("album"),
                    cover = call.argument<String>("cover"),
                    durationMs = call.argument<Int>("durationMs") ?: 0,
                )
                result.success(null)
            }

            "play" -> {
                audio.resume()
                result.success(null)
            }

            "pause" -> {
                audio.pause()
                result.success(null)
            }

            "seekTo" -> {
                audio.seekTo(call.argument<Int>("ms") ?: 0)
                result.success(null)
            }

            "stop" -> {
                audio.stop()
                result.success(null)
            }

            "release" -> {
                audio.release()
                result.success(null)
            }

            else -> result.notImplemented()
        }
    }

    /** Same four codes the Compose build stepped down its quality ladder for. */
    private fun undecodable(code: Int): Boolean =
        code == PlaybackException.ERROR_CODE_DECODING_FORMAT_UNSUPPORTED ||
            code == PlaybackException.ERROR_CODE_DECODER_INIT_FAILED ||
            code == PlaybackException.ERROR_CODE_DECODING_FAILED ||
            code == PlaybackException.ERROR_CODE_PARSING_CONTAINER_UNSUPPORTED

    fun release() {
        sink = null
        // The Audio and the media session belong to the application: a Flutter
        // engine teardown must not stop the foreground playback service.
        system.onCommand = null
    }
}
