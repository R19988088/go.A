/// The four blocks the 为你推荐 page is made of: the day's songs, the picks
/// for the listener, the charts and the playlists everyone gets. One fetch per
/// account; the pages share it instead of each asking the same four endpoints.
library;

import 'api.dart';
import 'models.dart';

class Discovery {
  const Discovery({
    this.daily = const <Track>[],
    this.recommended = const <Item>[],
    this.charts = const <Item>[],
    this.featured = const <Item>[],
  });

  /// The day's songs; the daily card opens them as one list.
  final List<Track> daily;

  /// 今日为你推荐: picked for the listener, empty before signing in.
  final List<Item> recommended;

  /// 官方榜单 / 排行榜: every chart, its top songs in [Item.preview].
  final List<Item> charts;

  /// 推荐歌单: the playlists the home page recommends.
  final List<Item> featured;

  static Discovery? _cache;
  static String? _cacheKey;

  static Discovery? cached(String key) =>
      _cacheKey == key && _cache != null ? _cache : null;

  /// Loads the four blocks at once, each failure kept to its own block: a
  /// broken chart endpoint must not blank the daily songs. Throws only when
  /// nothing at all came back, which is the page's retry state.
  static Future<Discovery> load(
    Api api,
    String key, {
    required bool signedIn,
    bool force = false,
  }) async {
    final cached = force ? null : Discovery.cached(key);
    if (cached != null) return cached;

    final featured = _guard(() => api.featuredPlaylists());
    final charts = _guard(() => api.charts());
    final daily = _guard(() => api.dailySongs());
    final recommended = signedIn
        ? _guard(() => api.recommendedPlaylists())
        : Future<List<Item>>.value(const <Item>[]);

    final data = Discovery(
      daily: await daily,
      recommended: await recommended,
      charts: await charts,
      featured: await featured,
    );
    if (data.daily.isEmpty && data.charts.isEmpty && data.featured.isEmpty) {
      throw Exception('推荐加载失败，检查一下网络');
    }
    _cache = data;
    _cacheKey = key;
    return data;
  }

  static void clear() {
    _cache = null;
    _cacheKey = null;
  }

  static Future<List<T>> _guard<T>(Future<List<T>> Function() task) async {
    try {
      return await task();
    } catch (_) {
      return <T>[];
    }
  }
}
