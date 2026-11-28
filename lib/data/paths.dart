/// Directories resolved once at startup: `filesDir` keeps the library JSON
/// exactly where the Compose build kept it, `cacheDir` holds stream downloads.
library;

import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'platform.dart';

class AppPaths {
  static String support = '';
  static String cache = '';

  static Future<void> init() async {
    final native = await PlatformBridge.paths();
    if (native != null) {
      support = native.$1;
      cache = native.$2;
      return;
    }
    support = (await getApplicationSupportDirectory()).path;
    cache = (await getTemporaryDirectory()).path;
  }

  /// Downloaded cloud uploads, decoded by the native alac player.
  static Directory cloudDir() =>
      Directory('$cache/cloud')..createSync(recursive: true);

  static String alacFile(String id) => '${cloudDir().path}/$id.m4a';
}
