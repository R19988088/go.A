/// Remembers what the library already fetched and where each list was scrolled
/// to, so going back into a playlist does not refetch it or jump to the top.
/// Tracks are process-wide; scroll offsets and the last tab survive restarts.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';

class SessionCache {  static const String _scrollKey = 'mygo.scrolls';
  static const String _tabKey = 'mygo.tab';

  static final Map<String, List<Track>> _tracks = <String, List<Track>>{};
  static final Map<String, ScrollController> _scrolls =
      <String, ScrollController>{};
  static final Map<String, double> _offsets = <String, double>{};

  static SharedPreferences? _prefs;
  static Timer? _saveTimer;
  static Tab? tab;

  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _prefs = prefs;
    final raw = prefs.getString(_scrollKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final map = jsonDecode(raw);
        if (map is Map) {
          for (final entry in map.entries) {
            final value = entry.value;
            if (value is num) {
              _offsets[entry.key.toString()] = value.toDouble();
            }
          }
        }
      } catch (_) {
        _offsets.clear();
      }
    }
    final name = prefs.getString(_tabKey);
    if (name != null) {
      for (final t in Tab.values) {
        if (t.name == name) {
          tab = t;
          break;
        }
      }
    }
  }

  static List<Track>? tracks(String key) => _tracks[key];

  static void putTracks(String key, List<Track> list) {
    _tracks[key] = list;
  }

  static void forget(String key) {
    _tracks.remove(key);
  }

  /// Signing out must not leave the previous account's playlists behind.
  static void clear() {
    _tracks.clear();
    // The lists that hold these controllers are unmounted in the same frame and
    // dispose them; disposing here, while still attached, would trip that.
    _scrolls.clear();
    _offsets.clear();
    _saveTimer?.cancel();
    tab = null;
    final prefs = _prefs;
    if (prefs != null) {
      unawaited(prefs.remove(_scrollKey));
      unawaited(prefs.remove(_tabKey));
    }
  }

  static void setTab(Tab value) {
    if (tab == value) return;
    tab = value;
    final prefs = _prefs;
    if (prefs != null) unawaited(prefs.setString(_tabKey, value.name));
  }

  /// Scroll position for a vertical list, keyed by whatever screen it belongs to.
  static ScrollController list(String key) {
    return _scrolls.putIfAbsent(key, () {
      final controller = _RestoringScrollController(key);
      controller.addListener(() => _remember(key, controller.offset));
      return controller;
    });
  }

  static void _remember(String key, double offset) {
    _offsets[key] = offset;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 300), () {
      _saveTimer = null;
      final prefs = _prefs;
      if (prefs == null) return;
      unawaited(prefs.setString(_scrollKey, jsonEncode(_offsets)));
    });
  }
}

/// Re-attaching a plain [ScrollController] resets the list to its original
/// `initialScrollOffset`, so leaving a playlist came back to where the grid was
/// the first time it opened. This one starts every new position at the offset
/// the list was last left at, which is what "back to where I was" means.
class _RestoringScrollController extends ScrollController {
  _RestoringScrollController(this.key);

  final String key;

  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) {
    return ScrollPositionWithSingleContext(
      physics: physics,
      context: context,
      initialPixels: SessionCache._offsets[key] ?? 0.0,
      keepScrollOffset: keepScrollOffset,
      oldPosition: oldPosition,
      debugLabel: debugLabel,
    );
  }
}
