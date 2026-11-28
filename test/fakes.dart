import 'dart:async';

import 'package:mygo_flutter/data/audio_bridge.dart';

/// Records what the shell asks of the native player, so the controller's queue
/// logic can be tested without an engine, a phone or a channel.
class FakeAudioOutput implements AudioOutput {
  void Function(int position, int duration)? progress;
  void Function()? end;
  void Function(int code, String message, bool undecodable)? error;
  void Function(bool playing)? playing;

  final List<String> calls = <String>[];
  String? lastUrl;
  String? lastLocal;
  String? lastAlac;

  @override
  void bind({
    required void Function(int position, int duration) onProgress,
    required void Function() onEnd,
    required void Function(int code, String message, bool undecodable) onError,
    required void Function(bool playing) onPlaying,
  }) {
    progress = onProgress;
    end = onEnd;
    error = onError;
    playing = onPlaying;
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
