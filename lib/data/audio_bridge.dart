/// The Dart side of the native playback kernel. Queue, index, quality and every
/// piece of UI state stay on this side; the channel only starts a source and
/// reports what the player did.
library;

import 'dart:async';

import 'package:flutter/services.dart';

/// What Dart is allowed to ask of the native player.
abstract class AudioOutput {
  void bind({
    required void Function(int position, int duration) onProgress,
    required void Function() onEnd,
    required void Function(int code, String message, bool undecodable) onError,
    required void Function(bool playing) onPlaying,
    void Function(String command)? onSystemCommand,
  });

  /// Pushes the current track to Android's media session: notification, lock
  /// screen and Bluetooth controls read this, while playback itself stays here.
  Future<void> setMetadata({
    required String title,
    required String artist,
    String? album,
    String? cover,
    required int durationMs,
  });

  Future<void> load(
    String url, {
    required String cacheKey,
    required Map<String, String> headers,
    required bool autoplay,
  });

  Future<void> loadLocal(String uri, bool autoplay);

  Future<void> playAlacFile(String path, bool autoplay);

  /// The same url handed to the platform player: it buffers as it plays, so a
  /// file ExoPlayer cannot decode starts without a full download first.
  Future<void> playStream(
    String url, {
    required Map<String, String> headers,
    required bool autoplay,
  });

  Future<void> play();

  Future<void> pause();

  Future<void> seekTo(int ms);

  Future<void> stop();

  Future<void> release();
}

class NativeAudioOutput implements AudioOutput {
  static const MethodChannel _methods = MethodChannel(
    'dev.mygo.cloudmusic/audio',
  );
  static const EventChannel _events = EventChannel(
    'dev.mygo.cloudmusic/audio/events',
  );

  StreamSubscription<dynamic>? _subscription;
  void Function(int position, int duration)? _onProgress;
  void Function()? _onEnd;
  void Function(int code, String message, bool undecodable)? _onError;
  void Function(bool playing)? _onPlaying;
  void Function(String command)? _onSystemCommand;

  @override
  void bind({
    required void Function(int position, int duration) onProgress,
    required void Function() onEnd,
    required void Function(int code, String message, bool undecodable) onError,
    required void Function(bool playing) onPlaying,
    void Function(String command)? onSystemCommand,
  }) {
    _onProgress = onProgress;
    _onEnd = onEnd;
    _onError = onError;
    _onPlaying = onPlaying;
    _onSystemCommand = onSystemCommand;
    _subscription?.cancel();
    _subscription = _events.receiveBroadcastStream().listen(_handle);
  }

  void _handle(dynamic event) {
    if (event is! Map) return;
    switch (event['type']) {
      case 'progress':
        _onProgress?.call(_int(event['position']), _int(event['duration']));
      case 'ended':
        _onEnd?.call();
      case 'error':
        _onError?.call(
          _int(event['code']),
          event['message'] as String? ?? '播放失败',
          event['undecodable'] == true,
        );
      case 'playing':
        _onPlaying?.call(event['playing'] == true);
      case 'command':
        final command = event['command'];
        if (command is String) _onSystemCommand?.call(command);
    }
  }

  int _int(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v) ?? 0;
    return 0;
  }

  Future<T?> _call<T>(String method, [Map<String, Object?>? args]) async {
    try {
      return await _methods.invokeMethod<T>(method, args);
    } catch (_) {
      // The engine is recreating or the platform is a test host: the Dart
      // player controller still tracks state and will retry on the next call.
      return null;
    }
  }

  @override
  Future<void> load(
    String url, {
    required String cacheKey,
    required Map<String, String> headers,
    required bool autoplay,
  }) => _call<void>('load', <String, Object?>{
    'url': url,
    'cacheKey': cacheKey,
    'headers': headers,
    'autoplay': autoplay,
  });

  @override
  Future<void> loadLocal(String uri, bool autoplay) => _call<void>(
    'loadLocal',
    <String, Object?>{'uri': uri, 'autoplay': autoplay},
  );

  @override
  Future<void> playAlacFile(String path, bool autoplay) => _call<void>(
    'playAlacFile',
    <String, Object?>{'path': path, 'autoplay': autoplay},
  );

  @override
  Future<void> playStream(
    String url, {
    required Map<String, String> headers,
    required bool autoplay,
  }) => _call<void>('stream', <String, Object?>{
    'url': url,
    'headers': headers,
    'autoplay': autoplay,
  });

  @override
  Future<void> setMetadata({
    required String title,
    required String artist,
    String? album,
    String? cover,
    required int durationMs,
  }) => _call<void>('setMetadata', <String, Object?>{
    'title': title,
    'artist': artist,
    'album': album,
    'cover': cover,
    'durationMs': durationMs,
  });

  @override
  Future<void> play() => _call<void>('play');

  @override
  Future<void> pause() => _call<void>('pause');

  @override
  Future<void> seekTo(int ms) =>
      _call<void>('seekTo', <String, Object?>{'ms': ms});

  @override
  Future<void> stop() => _call<void>('stop');

  @override
  Future<void> release() async {
    await _subscription?.cancel();
    _subscription = null;
    await _call<void>('release');
  }
}
