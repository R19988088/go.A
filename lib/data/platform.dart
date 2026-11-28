/// The handful of Android-only calls the app needs: the launch intent, the
/// document picker, the browser for the login link, and the Compose build's
/// SharedPreferences on first launch.
library;

import 'package:flutter/services.dart';

class PlatformBridge {
  static const MethodChannel _channel = MethodChannel(
    'dev.mygo.cloudmusic/platform',
  );

  /// Set by the app once it is ready; a file manager can hand over an audio uri
  /// at any point, including while the app is already running.
  static void Function(String path)? onOpenFile;

  static void install() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'openFile') {
        final path = call.arguments;
        if (path is String && path.isNotEmpty) onOpenFile?.call(path);
      }
      return null;
    });
  }

  static Future<Map<Object?, Object?>?> legacySession() async {
    try {
      final value = await _channel.invokeMethod<Map<Object?, Object?>>(
        'legacySession',
      );
      return value;
    } catch (_) {
      return null;
    }
  }

  static Future<String?> initialPath() async {
    try {
      return await _channel.invokeMethod<String>('initialPath');
    } catch (_) {
      return null;
    }
  }

  /// Android's real `filesDir` and `cacheDir`. Asking the app directly removes
  /// any doubt that the old `files/library/<uid>.json` is where we look.
  static Future<(String, String)?> paths() async {
    try {
      final value = await _channel.invokeMethod<Map<Object?, Object?>>('paths');
      final files = value?['files'];
      final cache = value?['cache'];
      if (files is String && cache is String && files.isNotEmpty) {
        return (files, cache);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  static Future<void> clearLegacySession() async {
    try {
      await _channel.invokeMethod<void>('clearLegacySession');
    } catch (_) {}
  }

  static Future<String?> legacyQuality() async {
    try {
      return await _channel.invokeMethod<String>('legacyQuality');
    } catch (_) {
      return null;
    }
  }

  static Future<String?> pickAudio() async {
    try {
      return await _channel.invokeMethod<String>('pickAudio');
    } catch (_) {
      return null;
    }
  }

  static Future<void> openUrl(String url) async {
    try {
      await _channel.invokeMethod<void>('openUrl', <String, Object?>{
        'url': url,
      });
    } catch (_) {
      // No browser installed: the login link is optional.
    }
  }
}
