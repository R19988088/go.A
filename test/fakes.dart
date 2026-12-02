import 'dart:async';

import 'package:mygo_flutter/data/audio_bridge.dart';

/// Records what the shell asks of the native player, so the controller's queue
/// logic can be tested without an engine, a phone or a channel.
class FakeAudioOutput implements AudioOutput {
  void Function(int position, int duration)? progress;
  void Function()? end;
  void Function(int code, String message, bool undecodable)? error;
  void Function(bool playing)? playing;
  void Function(String command)? systemCommand;

  final List<String> calls = <String>[];
  String? lastUrl;
  String? lastLocal;
  String? lastAlac;
  Map<String, Object?>? lastMetadata;

  @override
  void bind({
    required void Function(int position, int duration) onProgress,
    required void Function() onEnd,
    required void Function(int code, String message, bool undecodable) onError,
    required void Function(bool playing) onPlaying,
    void Function(String command)? onSystemCommand,
  }) {
    progress = onProgress;
    end = onEnd;
    error = onError;
    playing = onPlaying;
    systemCommand = onSystemCommand;
  }

  @override
  Future<void> setMetadata({
    required String title,
    required String artist,
    String? album,
    String? cover,
    required int durationMs,
  }) async {
    calls.add('setMetadata');
    lastMetadata = <String, Object?>{
      'title': title,
      'artist': artist,
      'album': album,
      'cover': cover,
      'durationMs': durationMs,
    };
  }

  @override
  Future<void> load(
    String url, {
    required String cacheKey,
    required Map<String, String> headers,
    required bool autoplay,
  }) async {
    calls.add('load');
    lastUrl = url;
  }

  @override
  Future<void> loadLocal(String uri, bool autoplay) async {
    calls.add('loadLocal');
    lastLocal = uri;
  }

  @override
  Future<void> playAlacFile(String path, bool autoplay) async {
    calls.add('playAlacFile');
    lastAlac = path;
  }

  @override
  Future<void> playStream(
    String url, {
    required Map<String, String> headers,
    required bool autoplay,
  }) async {
    calls.add('stream');
    lastUrl = url;
  }

  @override
  Future<void> play() async => calls.add('play');

  @override
  Future<void> pause() async => calls.add('pause');

  @override
  Future<void> seekTo(int ms) async => calls.add('seek:$ms');

  @override
  Future<void> stop() async => calls.add('stop');

  @override
  Future<void> release() async => calls.add('release');
}
