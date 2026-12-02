/// The chart behind the game, built on the device from the song's own audio
/// first: the attacks in the melody band decide *when* a note falls, and the
/// pitch and brightness of that instant decide *where* across the field it
/// lands. There are no lanes — a note sits at its own x, and the finger has to
/// meet it there.
///
/// Three kinds of note, as in the original:
///   * tap   — press it as it crosses the line;
///   * hold  — press and keep a finger on it until the tail runs out;
///   * slide — no head press: any finger resting on its x fires it as the line
///             passes, so a held finger sweeps a run of them.
/// Lyrics and a tempo grid are only fallbacks for a file the decoder refuses.
library;

import 'dart:math' as math;

import '../data/lyrics.dart';
import '../data/onsets.dart';

enum BeatKind { tap, hold, slide }

/// One note: when it reaches the line, where across the field it sits (0 is
/// the left edge, 1 the right; the note is drawn centred on it), what kind it
/// is, and for a hold how long the finger has to stay.
class BeatNote {
  const BeatNote(this.atMs, this.x, {this.kind = BeatKind.tap, this.holdMs = 0});

  final int atMs;
  final double x;
  final BeatKind kind;

  /// How long a hold keeps sounding after its head, in ms; 0 for other kinds.
  final int holdMs;

  bool get isHold => kind == BeatKind.hold;
  bool get isSlide => kind == BeatKind.slide;

  /// When a hold's tail runs out (same as [atMs] for taps and slides).
  int get endMs => atMs + holdMs;
}

/// How wide a note is, as a share of the screen — the original 0.11.
const double kNoteWidth = 0.11;

/// A slide is narrower than a tap, as in the original.
const double kSlideWidth = 0.08;

/// The field keeps this much air at either edge, so a note is never half cut.
const double kMargin = 0.07;

/// Holds and slides are judged 20% wider than taps — the original's WIDE_HALF.
const double kWideHalf = 0.6;

class Beatmap {
  const Beatmap({
    required this.notes,
    required this.durationMs,
    required this.fallMs,
    required this.fromLyrics,
    this.fromAudio = false,
  });

  final List<BeatNote> notes;
  final int durationMs;

  /// How long a note takes to travel from the top of the field to the line.
  /// 1500 ms is the middle setting: fast enough to read, slow enough to react.
  final int fallMs;

  /// True when the chart follows the song's lyric timestamps rather than a
  /// generated beat.
  final bool fromLyrics;

  /// True when the when and the where both came off the audio.
  final bool fromAudio;

  bool get isEmpty => notes.isEmpty;

  /// A hold scores its head and its tail separately, as in the original, so a
  /// chart has one more judgement than it has notes.
  int get judgements => notes.length + notes.where((n) => n.isHold).length;
}

/// Notes per second of the fallback chart (lyrics or tempo) when the platform
/// cannot read the song. OPUS's own charts come from the platform and are
/// denser; this is only what a decoder failure leaves us.
const double kNotesPerSecond = 3.4;

/// How long a note takes to fall in OPUS's own chart, in ms. The original has
/// one speed in the chart and the player's own speed setting; this build keeps
/// the middle speed.
const int kChartFallMs = 1500;

/// OPUS ships two tiers: the expert chart, and the veteran chart built from it.
enum GameLevel {
  expert('专家'),
  veteran('资深玩家');

  const GameLevel(this.label);

  final String label;
}

/// OPUS's expert chart, placed by the platform: when, where, what kind, how
/// long a hold runs. The game only draws these.
Beatmap chartBeatmap({
  required String trackId,
  required int durationMs,
  required List<ChartNote> notes,
}) {
  final total = durationMs > 0 ? durationMs : 180000;
  final placed = <BeatNote>[
    for (final n in notes)
      BeatNote(
        n.atMs,
        n.x.clamp(0.0, 1.0),
        kind: switch (n.kind) {
          'hold' => BeatKind.hold,
          'slide' => BeatKind.slide,
          _ => BeatKind.tap,
        },
        holdMs: n.holdMs,
      ),
  ];
  return Beatmap(
    notes: placed,
    durationMs: total,
    fallMs: kChartFallMs,
    fromLyrics: false,
    fromAudio: true,
  );
}

/// Closest two taps are kept apart; nearer ones are one beat to a thumb.
const int kMinHitGapMs = 140;

/// Two notes this close in time must not sit on top of each other.
const int kClashMs = 65;

/// The closest their centres may be before one is nudged sideways.
const double kClashX = 0.13;

const int _firstNoteMs = 2600;

Beatmap buildBeatmap({
  required String trackId,
  required int durationMs,
  Lyrics? lyrics,
  List<Onset> onsets = const <Onset>[],
  List<int> env = const <int>[],
  double envRate = 0,
}) {
  final total = durationMs > 0 ? durationMs : 180000;
  final seed = trackId.isEmpty ? 20261129 : trackId.hashCode;
  final audio = _fromAudio(onsets, total, env, envRate);
  if (audio != null && audio.length >= 20) {
    return Beatmap(
      notes: _clean(audio, total, kMinHitGapMs),
      durationMs: total,
      fallMs: kChartFallMs,
      fromLyrics: false,
      fromAudio: true,
    );
  }
  final tuned = lyrics != null
      ? _fromLyrics(lyrics, total, seed, kNotesPerSecond)
      : null;
  if (tuned != null && tuned.length >= 12) {
    return Beatmap(
      notes: _clean(tuned, total, kMinHitGapMs),
      durationMs: total,
      fallMs: kChartFallMs,
      fromLyrics: true,
    );
  }
  return Beatmap(
    notes: _clean(_fromTempo(total, seed), total, kMinHitGapMs),
    durationMs: total,
    fallMs: kChartFallMs,
    fromLyrics: false,
  );
}

/* ---------------------------------------------------------------- audio -- */

/// A note while the chart is still being decided: the audio read, plus the
/// kind the analysis gives it.
class _Raw {
  _Raw(this.t, this.atMs, this.pitch, this.centroid);

  final double t;
  final int atMs;
  final int pitch;
  final int centroid;
  BeatKind kind = BeatKind.tap;
  int holdMs = 0;
}

/// When and where come straight off the audio: the loudest attacks up to the
/// density a middle chart should have, each one placed by its rank of pitch
/// (half) and brightness (half) — the same mix the original game uses. Then the
/// original's two special notes are read off the same signal: a run of quick
/// melodic steps becomes a slide, and a note that keeps sounding becomes a
/// hold.
List<BeatNote>? _fromAudio(
  List<Onset> onsets,
  int total,
  List<int> env,
  double envRate,
) {
  final usable = <Onset>[
    for (final o in onsets)
      if (o.atMs >= _firstNoteMs && o.atMs < total - 900) o,
  ]..sort((a, b) => a.atMs.compareTo(b.atMs));
  if (usable.length < 24) return null;

  final target = math.min(
    1200,
    (total / 1000 * kNotesPerSecond).round(),
  );
  var gate = 0.0;
  if (usable.length > target) {
    final byStrength = <double>[for (final o in usable) o.strength]
      ..sort((a, b) => b.compareTo(a));
    gate = byStrength[target - 1];
  }

  final kept = <Onset>[];
  for (final o in usable) {
    if (o.strength < gate) continue;
    if (kept.isNotEmpty && o.atMs - kept.last.atMs < kMinHitGapMs) {
      // Two attacks inside one beat: the stronger one wins.
      if (o.strength > kept.last.strength) kept[kept.length - 1] = o;
      continue;
    }
    kept.add(o);
  }
  if (kept.length < 20) return null;

  final raw = <_Raw>[
    for (final o in kept) _Raw(o.atMs / 1000.0, o.atMs, o.pitch, o.centroid),
  ];

  _markSlides(raw);
  _markHolds(raw, env, envRate, total / 1000.0);

  final pitchRank = _rank(<num>[for (final n in raw) n.pitch]);
  final brightRank = _rank(<num>[for (final n in raw) n.centroid]);
  final notes = <BeatNote>[];
  for (final n in raw) {
    final u = 0.5 * pitchRank(n.pitch) + 0.5 * brightRank(n.centroid);
    final x = kMargin + (1 - 2 * kMargin) * u.clamp(0.0, 1.0);
    var settled = x;
    if (notes.isNotEmpty &&
        n.atMs - notes.last.atMs < kClashMs &&
        (settled - notes.last.x).abs() < kClashX) {
      // Too close to read as two notes: slide it sideways, and give up when
      // there is nowhere to go instead of stacking them.
      var placed = false;
      for (final d in <double>[0.17, -0.17, 0.28, -0.28]) {
        final nx = (x + d).clamp(kMargin, 1 - kMargin);
        if ((nx - notes.last.x).abs() >= kClashX) {
          settled = nx;
          placed = true;
          break;
        }
      }
      if (!placed) continue;
    }
    notes.add(BeatNote(n.atMs, settled, kind: n.kind, holdMs: n.holdMs));
  }
  return notes;
}

/// A slide is a quick melodic run: notes closer than 0.22 s each, at least four
/// of them, whose pitch actually moves. Tight runs are topped up when the audio
/// gave too few.
void _markSlides(List<_Raw> notes) {
  const slideGapMin = 0.08;
  const gapMax = 0.22;
  const slideMin = 4;
  final cap = math.max(6, (notes.length * 0.2).floor());

  final clusters = <List<int>>[];
  var i = 0;
  while (i < notes.length) {
    var j = i;
    while (j + 1 < notes.length) {
      final dt = notes[j + 1].t - notes[j].t;
      if (dt < slideGapMin || dt > gapMax) break;
      j++;
    }
    if (j - i + 1 >= 3) clusters.add(<int>[i, j]);
    i = j + 1;
  }

  int mark(int a, int b) {
    for (var k = a; k <= b; k++) {
      notes[k].kind = BeatKind.slide;
    }
    return b - a + 1;
  }

  var marked = 0;
  for (final c in clusters) {
    if (marked >= cap) break;
    final len = c[1] - c[0] + 1;
    if (len < slideMin) continue;
    var lo = 1 << 30;
    var hi = -(1 << 30);
    for (var k = c[0]; k <= c[1]; k++) {
      final p = notes[k].pitch;
      if (p < lo) lo = p;
      if (p > hi) hi = p;
    }
    // No melodic movement: a burst of the same note is not a slide.
    if (hi - lo < 2) continue;
    marked += mark(c[0], c[1]);
  }

  final minTarget = math.min(
    cap,
    math.max(8, (notes.length * 0.06).floor()),
  );
  if (marked < minTarget) {
    final candidates = <MapEntry<List<int>, double>>[
      for (final c in clusters)
        if (c[1] - c[0] + 1 >= 3)
          MapEntry(
            c,
            (notes[c[1]].t - notes[c[0]].t) / math.max(1, c[1] - c[0]),
          ),
    ]..sort((a, b) => a.value.compareTo(b.value));
    for (final c in candidates) {
      if (marked >= minTarget) break;
      if (notes[c.key[0]].kind == BeatKind.slide) continue;
      marked += mark(c.key[0], c.key[1]);
    }
  }
}

/// A hold keeps sounding after its attack: the melody band is still at least
/// half as loud 0.18–0.34 s later, and stays above 0.4 of the attack until it
/// fades or until the next note is due, up to 1.4 s long.
void _markHolds(
  List<_Raw> notes,
  List<int> env,
  double envRate,
  double durationSec,
) {
  if (env.isEmpty || envRate <= 0) return;
  final maxHolds = (notes.length * 0.3).floor();
  var count = 0;
  final last = env.length - 1;

  int frame(double t) => (t * envRate).round().clamp(0, last);

  for (var i = 0; i < notes.length && count < maxHolds; i++) {
    final n = notes[i];
    if (n.kind == BeatKind.slide) continue;
    final gap = (i + 1 < notes.length ? notes[i + 1].t : durationSec) - n.t;
    if (gap < 0.45) continue;

    final f0 = frame(n.t);
    var e0 = 0;
    for (var f = math.max(0, f0 - 1); f <= math.min(last, f0 + 3); f++) {
      e0 = math.max(e0, env[f]);
    }
    if (e0 <= 0) continue;

    var e1 = 0;
    final fa = frame(n.t + 0.18);
    final fb = frame(n.t + 0.34);
    for (var f = fa; f <= math.min(last, fb); f++) {
      e1 = math.max(e1, env[f]);
    }
    // Not sustained: it was a drum hit, not a voice holding a note.
    if (e1 < 0.45 * e0) continue;

    final cap = math.min(1.4, gap * 0.72);
    if (cap < 0.35) continue;
    var d = 0.25;
    while (d < cap) {
      if (env[frame(n.t + d)] < 0.4 * e0) break;
      d += 0.05;
    }
    final hold = math.min(cap, math.max(0.35, d));
    n.kind = BeatKind.hold;
    n.holdMs = (hold * 1000).round();
    count++;
  }
}

/// Mid-rank of every value, so equal pitches still spread out instead of
/// piling on one x.
double Function(num) _rank(List<num> values) {
  final sorted = <num>[...values]..sort();
  final n = sorted.isEmpty ? 1 : sorted.length;
  return (num value) {
    var lo = 0;
    var hi = sorted.length;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (sorted[mid] < value) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    var lo2 = 0;
    var hi2 = sorted.length;
    while (lo2 < hi2) {
      final mid = (lo2 + hi2) >> 1;
      if (sorted[mid] <= value) {
        lo2 = mid + 1;
      } else {
        hi2 = mid;
      }
    }
    return ((lo + lo2) / 2) / n;
  };
}

/* --------------------------------------------------------------- lyrics -- */

List<BeatNote>? _fromLyrics(
  Lyrics lyrics,
  int total,
  int seed,
  double notesPerSecond,
) {
  final lines = <LyricLine>[
    for (final line in lyrics.lines)
      if (line.text.trim().isNotEmpty && line.atMs < total - 900) line,
  ];
  if (lines.length < 8) return null;

  final rnd = math.Random(seed);
  final spread = _Spread(rnd);
  final out = <BeatNote>[];
  for (var i = 0; i < lines.length; i++) {
    final start = lines[i].atMs;
    if (start < _firstNoteMs) continue;
    final next = i + 1 < lines.length ? lines[i + 1].atMs : start + 2200;
    // A line's own sung span, not the silence after it: a long instrumental
    // break must stay empty instead of being filled with filler notes.
    final span = math.min(math.max(next - start - 80, 220), 2600);
    final gap = 1000 / notesPerSecond;
    final count = math.min(6, math.max(1, (span / gap).round()));
    final step = span / count;
    for (var k = 0; k < count; k++) {
      final at = start + 60 + (step * k).round();
      out.add(BeatNote(at, spread.next()));
      // A chord is where the voice lands and there is room around it.
      if (k == 0 && count >= 3 && step >= 480 && rnd.nextDouble() < 0.14) {
        final other = spread.other();
        if ((other - out.last.x).abs() >= kClashX) {
          out.add(BeatNote(at, other));
        }
      }
    }
  }
  return out;
}

/* --------------------------------------------------------------- tempo -- */

List<BeatNote> _fromTempo(int total, int seed) {
  final rnd = math.Random(seed);
  final bpm = 96 + rnd.nextInt(33);
  final eighth = (60000 / bpm / 2).round();
  final spread = _Spread(rnd);
  final out = <BeatNote>[];
  var t = _firstNoteMs;
  var step = 0;
  while (t < total - 2000) {
    final bar = step ~/ 8;
    final inRest = bar % 4 == 3;
    if (!inRest) {
      final downbeat = step % 2 == 0;
      final chance = downbeat ? 0.92 : 0.6;
      if (rnd.nextDouble() < chance) {
        out.add(BeatNote(t, spread.next()));
      }
    }
    t += eighth;
    step++;
  }
  return out;
}

/// Picks where the next note sits without ever hammering one spot: it walks
/// between five anchors and avoids repeating a side twice in a row.
class _Spread {
  _Spread(this._random);

  final math.Random _random;
  static const List<double> _anchors = <double>[0.5, 0.34, 0.66, 0.22, 0.78];
  int _last = 1;
  int _run = 1;

  double next() {
    var index = _last;
    for (var attempt = 0; attempt < 4; attempt++) {
      final pick = _random.nextInt(_anchors.length);
      if (pick == _last && _run >= 2) continue;
      index = pick;
      break;
    }
    _run = index == _last ? _run + 1 : 1;
    _last = index;
    return _anchors[index];
  }

  /// The far side of the current anchor, for a chord.
  double other() => 1.0 - _anchors[_last];
}

/* ------------------------------------------------------------- cleanup -- */

List<BeatNote> _clean(List<BeatNote> notes, int total, int minGapMs) {
  final sorted = <BeatNote>[
    for (final n in notes)
      if (n.atMs >= _firstNoteMs && n.atMs < total - 400) n,
  ]..sort((a, b) {
      final byTime = a.atMs.compareTo(b.atMs);
      return byTime != 0 ? byTime : a.x.compareTo(b.x);
    });
  final out = <BeatNote>[];
  for (final n in sorted) {
    final x = n.x.clamp(kMargin, 1 - kMargin);
    final previous = out.isEmpty ? null : out.last;
    // Slides are meant to be close together; only plain taps keep the
    // thumb-sized gap.
    if (previous != null &&
        n.kind == BeatKind.tap &&
        previous.kind == BeatKind.tap &&
        n.atMs - previous.atMs < minGapMs &&
        (x - previous.x).abs() < kClashX) {
      continue;
    }
    out.add(BeatNote(n.atMs, x, kind: n.kind, holdMs: n.holdMs));
  }
  return out;
}
