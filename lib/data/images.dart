/// One disk cache for covers, shared by every screen. The plan asks for 256 MB;
/// flutter_cache_manager caps by object count rather than bytes, and a 360–400
/// px cover is roughly 0.35 MB, so ~720 objects lands on the same budget while
/// keeping the policy (LRU, 30 days) simple.
library;

import 'package:flutter_cache_manager/flutter_cache_manager.dart';

class MyGoImages {
  /// The NetEase CDN rejects Dart-io's default user agent with a 403, while
  /// the Compose build's OkHttp agent is served normally.
  static const Map<String, String> headers = <String, String>{
    'User-Agent': 'okhttp/4.12.0',
  };

  static final CacheManager manager = CacheManager(
    Config(
      'mygo_images',
      maxNrOfCacheObjects: 720,
      stalePeriod: const Duration(days: 30),
    ),
  );
}
