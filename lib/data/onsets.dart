/// The Dart side of the song reader: the game asks for the attacks, their
/// pitch, and the melody band's loudness over time; Android decodes the file
/// and answers, and the answer is kept on disk so a second run of the same song
/// starts instantly and offline.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import 'paths.dart';

/// One attack read from the song: when it happens (ms from the start), how hard
/// it lands (relative to the loudest one, 0..1), the melody pitch it carries
/// (MIDI, 48..96) and the spectral centroid of that instant (Hz). The pitch and
/// the centroid are what place the note across the field.
class Onset {
  const Onset(this.atMs, this.strength, this.pitch, this.centroid);

  final int atMs;
  final double strength;
  final int pitch;
  final int centroid;
}

/// One note as the platform chart generator placed it: when it meets the line,
/// where across the field, what kind, and how long a hold runs. This is OPUS's
/// own output — the game does not lay the notes out itself.
class ChartNote {
  const ChartNote({
    required this.atMs,
    required this.x,
    required this.kind,
    this.holdMs = 0,
    this.base = false,
  });

  final int atMs;
  final double x;

  /// tap, hold or slide.
  final String kind;
  final int holdMs;

  /// True for the expert notes a veteran chart keeps verbatim.
  final bool base;
}

/// Everything one decode yields: the attacks, plus the melody band's energy per
/// frame (0..255, loudest frame = 255) and how many frames a second there are.
/// A note that keeps sounding after its attack becomes a hold, and that reading
/// comes off [env] — the same signal the original game uses.
class OnsetRead {
  const OnsetRead({
    this.notes = const <Onset>[],
    this.env = const <int>[],
    this.envRate = 0,
    this.expert = const <ChartNote>[],
    this.veteran = const <ChartNote>[],
  });

  static const OnsetRead none = OnsetRead();

  final List<Onset> notes;
  final List<int> env;
  final double envRate;

  /// The two charts OPUS makes from one song. Empty when the decoder refused
  /// the file and the page has to fall back to lyrics or a tempo chart.
  final List<ChartNote> expert;
  final List<ChartNote> veteran;

  bool get isEmpty => notes.isEmpty;
  int get length => notes.length;
}

/// Where the chart's notes come from. The app uses [NativeOnsetReader]; tests
/// hand in a fixed list.
abstract class OnsetReader {
  Future<OnsetRead> read(
    String key, {
    required String source,
    Map<String, String> headers = const <String, String>{},
    int maxMs = 240000,
  });
}

class NativeOnsetReader implements OnsetReader {
  const NativeOnsetReader();

  static const MethodChannel _platform = MethodChannel(
    'dev.mygo.cloudmusic/platform',
  );

  /// A four-minute song is about ten thousand STFT frames plus a pitch pass per
  /// note: a second or two on a phone. A far-away stream or a cold codec must
  /// not hold the game hostage, so the wait is capped and the tempo chart is
  /// always a usable fallback.
  static const Duration _limit = Duration(seconds: 30);

  @override
  Future<OnsetRead> read(
    String key, {
    required String source,
    Map<String, String> headers = const <String, String>{},
    int maxMs = 240000,
  }) async {
    final cached = await _cached(key);
    if (cached != null && cached.notes.isNotEmpty) return cached;
    OnsetRead found;
    try {
      final raw = await _platform
          .invokeMethod<Map<dynamic, dynamic>>('analyzeOnsets', <String, Object?>{
            'source': source,
            'headers': headers,
            'maxMs': maxMs,
          })
          .timeout(_limit);
      found = _decode(raw);
    } catch (_) {
      found = OnsetRead.none;
    }
    // A handful of points means the file could not be read as audio (alac on
    // this phone, a stream that refused range requests): keep the fallback and
    // do not poison the cache with it.
    if (found.notes.length >= 24) await _store(key, found);
    return found;
  }

  OnsetRead _decode(Map<dynamic, dynamic>? raw) {
    if (raw == null) return OnsetRead.none;
    final rows = raw['notes'];
    final env = raw['env'];
    final fps = raw['fps'];
    final notes = <Onset>[];
    for (final row in (rows is List ? rows : const <dynamic>[])) {
      final onset = _onset(row);
      if (onset != null) notes.add(onset);
    }
    return OnsetRead(
      notes: notes,
      env: <int>[
        for (final v in (env is List ? env : const <dynamic>[]))
          if (v is num) v.toInt().clamp(0, 255),
      ],
      envRate: (fps as num?)?.toDouble() ?? 0,
      expert: _chart(raw['expert']),
      veteran: _chart(raw['veteran']),
    );
  }

  List<ChartNote> _chart(Object? rows) {
    final out = <ChartNote>[];
    for (final row in (rows is List ? rows : const <dynamic>[])) {
      Object? t;
      Object? x;
      Object? kind;
      Object? hold;
      Object? base;
      if (row is Map) {
        t = row['t'];
        x = row['x'];
        kind = row['k'];
        hold = row['h'];
        base = row['b'];
      } else if (row is List && row.length >= 5) {
        // The cache stores rows as plain lists to keep the file small.
        t = row[0];
        x = row[1];
        kind = row[2];
        hold = row[3];
        base = row[4];
      }
      if (t is! num || x is! num) continue;
      out.add(
        ChartNote(
          atMs: t.toInt(),
          x: x.toDouble(),
          kind: kind is String ? kind : 'tap',
          holdMs: (hold is num) ? hold.toInt() : 0,
          base: base == 1 || base == true,
        ),
      );
    }
    return out;
  }

  /// A row from the platform channel is a map; one read back from the cache is
  /// a plain list. Both mean the same four numbers.
  Onset? _onset(Object? row) {
    if (row is Map && row['t'] is num) {
      return Onset(
        (row['t'] as num).toInt(),
        (row['s'] as num?)?.toDouble() ?? 0.0,
        (row['p'] as num?)?.toInt() ?? 60,
        (row['c'] as num?)?.toInt() ?? 500,
      );
    }
    if (row is List && row.length >= 4 && row[0] is num) {
      return Onset(
        (row[0] as num).toInt(),
        (row[1] as num).toDouble(),
        (row[2] as num).toInt(),
        (row[3] as num).toInt(),
      );
    }
    return null;
  }

  File? _file(String key) {
    if (AppPaths.cache.isEmpty) return null;
    final safe = key.replaceAll(RegExp(r'[^0-9A-Za-z_-]'), '_');
    return File('${AppPaths.cache}/onsets/$safe.json');
  }

  /// The cache carries the envelope too: the holds are part of the chart, and a
  /// chart read once must not come back without them.
  Future<OnsetRead?> _cached(String key) async {
    final file = _file(key);
    if (file == null || !await file.exists()) return null;
    try {
      final json = jsonDecode(await file.readAsString());
      final read = json is Map
          ? _decode(json)
          : json is List
          ? _decode(<String, Object>{'notes': json})
          : null;
      if (read == null || read.notes.isEmpty) return null;
      // A chart cached before the envelope came along has no holds and cannot
      // get them back: decode once more instead of shipping a poorer chart.
      if (read.env.isEmpty) return null;
      // A chart cached before OPUS's generator ran has no placed notes: the
      // game would have to lay them out itself, which is not the same chart.
      if (read.expert.isEmpty) return null;
      return read;
    } catch (_) {
      return null;
    }
  }

  /// Rows for the cache: time, x, kind, hold, whether it is an expert base
  /// note. Pitch and centroid are only needed to place a note, and the
  /// platform has already placed it.
  List<List<Object>> _rows(List<ChartNote> notes) => <List<Object>>[
    for (final n in notes)
      <Object>[n.atMs, n.x, n.kind, n.holdMs, n.base ? 1 : 0],
  ];

  Future<void> _store(String key, OnsetRead read) async {
    final file = _file(key);
    if (file == null) return;
    try {
      await file.parent.create(recursive: true);
      await file.writeAsString(
        jsonEncode(<String, Object>{
          'notes': <List<Object>>[
            for (final o in read.notes)
              <Object>[o.atMs, o.strength, o.pitch, o.centroid],
          ],
          'env': read.env,
          'fps': read.envRate,
          'expert': _rows(read.expert),
          'veteran': _rows(read.veteran),
        }),
      );
    } catch (_) {
      // A cache miss only costs the next decode.
    }
  }
}
