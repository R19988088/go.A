/// The last thing the player was doing, kept across process death.
///
/// The legacy Compose build forgot this on a cold start and fell back to the
/// first favourite; the Flutter build restores the last selected track (and the
/// queue around it) so the capsule is where the user left it. Nothing here
/// starts audio: the restored state is idle until the user presses play.
library;

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';

class PlayerSnapshot {
  const PlayerSnapshot({
    required this.track,
    this.queue = const <Track>[],
    this.index = -1,
    this.source,
    this.cover,
    this.positionMs = 0,
    this.durationMs = 0,
    this.localPath,
  });

  final Track track;
  final List<Track> queue;
  final int index;
  final String? source;
  final String? cover;
  final int positionMs;
  final int durationMs;
  final String? localPath;
}

class PlayerSession {
  static const String _key = 'mygo.player';

  static Future<PlayerSnapshot?> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null || raw.isEmpty) return null;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final trackMap = map['track'];
      if (trackMap is! Map) return null;
      final track = _track(trackMap.cast<String, dynamic>());
      if (track.name.isEmpty) return null;
      final queue = <Track>[];
      final storedQueue = map['queue'];
      if (storedQueue is List) {
        for (final entry in storedQueue) {
          if (entry is Map) {
            final t = _track(entry.cast<String, dynamic>());
            if (t.name.isNotEmpty) queue.add(t);
          }
        }
      }
      final index = (map['index'] as num?)?.toInt() ?? -1;
      return PlayerSnapshot(
        track: track,
        queue: queue,
        index: queue.isEmpty ? -1 : index.clamp(0, queue.length - 1),
        source: map['source'] as String?,
        cover: map['cover'] as String?,
        positionMs: (map['position'] as num?)?.toInt() ?? 0,
        durationMs: (map['duration'] as num?)?.toInt() ?? 0,
        localPath: map['localPath'] as String?,
      );
    } catch (_) {
      return null;
    }
  }

  static Future<void> save(PlayerSnapshot snapshot) async {
    final prefs = await SharedPreferences.getInstance();
    final map = <String, Object?>{
      'track': _map(snapshot.track),
      'queue': <Object>[for (final t in snapshot.queue) _map(t)],
      'index': snapshot.index,
      'source': snapshot.source,
      'cover': snapshot.cover,
      'position': snapshot.positionMs,
      'duration': snapshot.durationMs,
      'localPath': snapshot.localPath,
    };
    try {
      await prefs.setString(_key, jsonEncode(map));
    } catch (_) {
      // A huge queue must never take the player down; losing the snapshot is
      // better than failing a tap.
    }
  }

  static Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
  }

  static Map<String, Object?> _map(Track t) => <String, Object?>{
    'name': t.name,
    'artist': t.artist,
    'dur': t.dur,
    'cover': t.cover,
    'vip': t.vip,
    'alias': t.alias,
    'id': t.id,
    'ms': t.ms,
    'cloud': t.cloud,
    'size': t.size,
    'path': t.path,
  };

  static Track _track(Map<String, dynamic> m) => Track(
    name: m['name'] as String? ?? '',
    artist: m['artist'] as String? ?? '',
    dur: m['dur'] as String? ?? '',
    cover: m['cover'] as String?,
    vip: m['vip'] as bool? ?? false,
    alias: m['alias'] as String?,
    id: m['id'] as String? ?? '',
    ms: (m['ms'] as num?)?.toInt() ?? 0,
    cloud: m['cloud'] as bool? ?? false,
    size: m['size'] as String? ?? '',
    path: m['path'] as String? ?? '',
  );
}
