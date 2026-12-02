import 'package:flutter_test/flutter_test.dart';
import 'package:mygo_flutter/data/lyrics.dart';
import 'package:mygo_flutter/data/onsets.dart';
import 'package:mygo_flutter/game/beatmap.dart';
import 'package:mygo_flutter/game/run.dart';

/// A lyric sheet with evenly spaced lines, the shape most songs have.
Lyrics sheet(int lines, {int step = 2000, int first = 4000}) => Lyrics(
  lines: <LyricLine>[
    for (var i = 0; i < lines; i++) LyricLine(first + i * step, '第 $i 句歌词'),
  ],
);

/// A read of a song: a strong attack on every beat, a softer one between, the
/// pitch rising across the song so the notes have somewhere to spread.
List<Onset> read(int untilMs) => <Onset>[
  for (var t = 3000; t < untilMs; t += 800)
    Onset(t, 0.9, 50 + (t ~/ 8000).clamp(0, 40), 400 + (t ~/ 2000).clamp(0, 1200)),
  for (var t = 3400; t < untilMs; t += 800)
    Onset(t, 0.25, 48 + (t ~/ 9000).clamp(0, 40), 300),
];

void main() {
  test('with timed lyrics, notes land on the lines inside the field', () {
    final map = buildBeatmap(
      trackId: '1001',
      durationMs: 120000,
      lyrics: sheet(40),
    );

    expect(map.fromLyrics, isTrue);
    expect(map.fromAudio, isFalse);
    expect(map.notes.length, greaterThan(60));
    expect(map.notes.first.atMs, greaterThanOrEqualTo(2600));
    expect(map.notes.last.atMs, lessThan(120000));

    for (var i = 1; i < map.notes.length; i++) {
      expect(map.notes[i].atMs, greaterThanOrEqualTo(map.notes[i - 1].atMs));
    }
    for (final note in map.notes) {
      expect(note.x, inInclusiveRange(kMargin, 1 - kMargin));
    }

    // Every line is sung on, not skipped: a note starts within the first
    // half-second of it.
    final lyric = sheet(40);
    for (final line in lyric.lines.skip(1)) {
      final hit = map.notes.any(
        (n) => n.atMs >= line.atMs && n.atMs < line.atMs + 500,
      );
      expect(hit, isTrue, reason: 'line at ${line.atMs} has no note');
    }
  });

  test('without lyrics the chart keeps a tempo and stays playable', () {
    final map = buildBeatmap(trackId: '2002', durationMs: 180000);
    expect(map.fromLyrics, isFalse);
    expect(map.fromAudio, isFalse);
    expect(map.notes.length, greaterThan(100));
    expect(map.notes.first.atMs, greaterThanOrEqualTo(2600));
    expect(map.notes.last.atMs, lessThan(180000 - 400));
    expect(map.fallMs, 1500);
  });

  test('the same song always gets the same chart', () {
    final a = buildBeatmap(trackId: '3003', durationMs: 90000);
    final b = buildBeatmap(trackId: '3003', durationMs: 90000);
    expect(a.notes.length, b.notes.length);
    for (var i = 0; i < a.notes.length; i++) {
      expect(a.notes[i].atMs, b.notes[i].atMs);
      expect(a.notes[i].x, b.notes[i].x);
    }
  });

  test('a lyric sheet with too few lines falls back to the tempo chart', () {
    final map = buildBeatmap(
      trackId: '5005',
      durationMs: 60000,
      lyrics: sheet(3),
    );
    expect(map.fromLyrics, isFalse);
  });

  test('notes sit on the attacks read off the song', () {
    final onsets = read(118000);
    final map = buildBeatmap(
      trackId: '7007',
      durationMs: 120000,
      onsets: onsets,
      lyrics: sheet(40),
    );

    expect(map.fromAudio, isTrue);
    expect(map.fromLyrics, isFalse);
    expect(map.notes.length, greaterThan(100));
    expect(map.notes.first.atMs, greaterThanOrEqualTo(2600));
    expect(map.notes.last.atMs, lessThan(120000 - 400));

    final attacks = <int>{for (final o in onsets) o.atMs};
    for (final note in map.notes) {
      expect(attacks.contains(note.atMs), isTrue, reason: '${note.atMs} is invented');
      expect(note.x, inInclusiveRange(kMargin, 1 - kMargin));
    }
    for (var i = 1; i < map.notes.length; i++) {
      expect(map.notes[i].atMs, greaterThanOrEqualTo(map.notes[i - 1].atMs));
      final step = map.notes[i].atMs - map.notes[i - 1].atMs;
      // Chords share a time; anything else keeps a thumb-sized gap.
      if (step != 0) expect(step, greaterThanOrEqualTo(kMinHitGapMs));
    }
  });

  test('a higher pitch lands further right, with no lanes to fall into', () {
    // Two attacks at the same strength: only the pitch and the brightness can
    // tell them apart, and the field has to spread them.
    final onsets = <Onset>[
      for (var i = 0; i < 40; i++)
        Onset(3000 + i * 400, 0.8, 48 + i, 300 + i * 15),
    ];
    final map = buildBeatmap(trackId: '7100', durationMs: 60000, onsets: onsets);
    expect(map.fromAudio, isTrue);
    expect(map.notes.length, greaterThan(20));

    final xs = <double>[];
    for (var i = 1; i < map.notes.length; i++) {
      xs.add(map.notes[i].x);
    }
    final distinct = xs.toSet();
    // The chart is not a two-lane grid: the notes read as a spread of positions.
    expect(distinct.length, greaterThan(5));
    // And it is monotone in pitch, monotone in brightness: the last note is
    // right of the first by a real distance.
    expect(map.notes.last.x, greaterThan(map.notes.first.x + 0.2));
  });

  test('the platform chart is drawn exactly where it was placed', () {
    // OPUS lays the notes out itself; the game maps them one to one and never
    // re-places or re-times them.
    final chart = <ChartNote>[
      const ChartNote(atMs: 3000, x: 0.2, kind: 'tap'),
      const ChartNote(atMs: 4200, x: 0.5, kind: 'hold', holdMs: 700),
      const ChartNote(atMs: 5100, x: 0.8, kind: 'slide'),
      const ChartNote(atMs: 6000, x: 0.25, kind: 'tap'),
    ];
    final map = chartBeatmap(
      trackId: '8801',
      durationMs: 90000,
      notes: chart,
    );
    expect(map.notes.length, chart.length);
    for (var i = 0; i < chart.length; i++) {
      expect(map.notes[i].atMs, chart[i].atMs);
      expect(map.notes[i].x, closeTo(chart[i].x, 1e-9));
    }
    expect(map.notes[1].kind, BeatKind.hold);
    expect(map.notes[1].holdMs, 700);
    expect(map.notes[2].kind, BeatKind.slide);
    expect(map.fallMs, kChartFallMs);
  });

  test('OPUS windows are symmetrical and tighten from good to perfect', () {
    // 0.05 / 0.10 / 0.15 s in the original; nothing extra on the early side.
    expect(kPerfectMs, 50);
    expect(kGreatMs, 100);
    expect(kGoodMs, 150);
    expect(kEarlySlackMs, 0);
  });

  test('two attacks inside one hit are one note', () {
    final onsets = <Onset>[
      for (var t = 3000; t < 90000; t += 800) Onset(t, 0.6, 60, 500),
      const Onset(5000, 0.2, 60, 500),
      const Onset(5050, 0.95, 60, 500),
    ];
    final map = buildBeatmap(trackId: '8008', durationMs: 90000, onsets: onsets);
    final aroundFive = map.notes.where((n) => n.atMs >= 4800 && n.atMs <= 5200);
    expect(aroundFive.length, 1);
    expect(aroundFive.first.atMs, 5050);
  });

  test('a read with too few attacks falls back instead of shipping a stub', () {
    final map = buildBeatmap(
      trackId: '9009',
      durationMs: 60000,
      onsets: <Onset>[for (var t = 3000; t < 60000; t += 5000) Onset(t, 0.8, 60, 500)],
    );
    expect(map.fromAudio, isFalse);
    expect(map.notes.length, greaterThan(100));
  });

  test('a quick melodic run becomes a slide, not a pile of taps', () {
    // 150 ms apart, the pitch walking up: exactly the shape the original
    // turns into a slide chain.
    final onsets = <Onset>[
      for (var i = 0; i < 60; i++)
        Onset(3000 + i * 150, 0.85, 50 + (i % 12), 520),
    ];
    final map = buildBeatmap(trackId: '7200', durationMs: 40000, onsets: onsets);
    expect(map.fromAudio, isTrue);

    final slides = map.notes.where((n) => n.isSlide).toList();
    expect(slides.length, greaterThanOrEqualTo(4));
    // A slide keeps the next slide within a finger sweep of the last one.
    for (var i = 1; i < slides.length; i++) {
      final gap = slides[i].atMs - slides[i - 1].atMs;
      if (gap > 0 && gap < 300) {
        expect(gap, greaterThanOrEqualTo(80), reason: 'slid too close');
      }
    }
    expect(map.judgements, map.notes.length, reason: 'slides score once');
  });

  test('a note that keeps sounding becomes a hold', () {
    final onsets = <Onset>[
      for (var t = 3000; t < 30000; t += 1000) Onset(t, 0.9, 60 + (t % 500 ~/ 50), 500),
    ];
    // The melody band stays loud everywhere: every attack is sustained.
    final env = <int>[for (var i = 0; i < 1800; i++) 255];
    final map = buildBeatmap(
      trackId: '7300',
      durationMs: 40000,
      onsets: onsets,
      env: env,
      envRate: 43,
    );
    expect(map.fromAudio, isTrue);
    final holds = map.notes.where((n) => n.isHold).toList();
    expect(holds, isNotEmpty);
    for (final h in holds) {
      // The original's bounds: at least 0.35 s, never over 1.4 s.
      expect(h.holdMs, inInclusiveRange(350, 1400));
    }
    // The head and the tail are two judgements.
    expect(map.judgements, map.notes.length + holds.length);
  });

  test('without the melody envelope there are no holds, only taps', () {
    final onsets = <Onset>[
      for (var t = 3000; t < 30000; t += 1000) Onset(t, 0.9, 60, 500),
    ];
    final map = buildBeatmap(trackId: '7400', durationMs: 40000, onsets: onsets);
    expect(map.fromAudio, isTrue);
    expect(map.notes.where((n) => n.isHold), isEmpty);
  });
}
