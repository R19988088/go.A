/// Judgement, combo and score. Pure Dart so the windows can be tested without
/// a phone or a frame; the page only feeds it the song clock and where across
/// the field the fingers are resting.
///
/// Three things can be pressed, as in the original:
///   * a tap is one press inside its window;
///   * a hold is a head press plus a finger that keeps covering it until the
///     tail runs out — its head and its tail are two judgements;
///   * a slide needs no head press at all: any finger resting on it fires it
///     as the line passes, so one held finger sweeps a run of slides.
library;

import 'dart:math' as math;

import 'beatmap.dart';

enum Judge { perfect, great, good, miss }

/// OPUS's hit windows, in milliseconds: perfect, great and good, symmetrical
/// around the line — a press early or late by the same amount judges the same.
const int kPerfectMs = 50;
const int kGreatMs = 100;
const int kGoodMs = 150;
const int kEarlySlackMs = 0;

/// The finger may land this far outside a note's own body and still count —
/// a thumb is wider than the note, and pressing its edge is honest.
const double kReach = 0.05;

/// A hold forgives a little more while it is being kept: a hand drifting by a
/// hair is still holding the note, which is the original's HOLD_SLACK.
const double kHoldSlack = 0.08;

/// What a note is worth before the combo bonus.
const int _perfect = 1000;
const int _great = 700;
const int _good = 400;

/// The combo adds up to 120 points per note at 60 — enough to matter, never
/// enough to drown out actually hitting the notes.
const int _comboCap = 60;
const int _comboStep = 2;

class Hit {
  const Hit(this.noteIndex, this.judge, this.atMs, this.x, {this.tail = false});

  final int noteIndex;
  final Judge judge;

  /// When the hit (or miss) was recorded, for the effect that draws it.
  final int atMs;

  /// Where the note sat across the field, so the effect lands on it.
  final double x;

  /// True when this is a hold's tail rather than its head: the effect at the
  /// end of a long note reads differently from the one at its start.
  final bool tail;
}

class GameRun {
  GameRun(this.map) : _states = List<int>.filled(map.notes.length, 0);

  final Beatmap map;

  /// 0 = untouched, otherwise `Judge.index + 1`.
  final List<int> _states;

  int _scan = 0;
  int _judged = 0;
  int _score = 0;
  int _combo = 0;
  int _maxCombo = 0;
  int _weight = 0;

  /// The hold being kept right now, or -1. Its head has already been judged;
  /// only the tail is still open.
  int _holding = -1;
  int _holdFrom = 0;

  final Map<Judge, int> _counts = <Judge, int>{
    Judge.perfect: 0,
    Judge.great: 0,
    Judge.good: 0,
    Judge.miss: 0,
  };

  static final Judge _missed = Judge.miss;

  int get score => _score;
  int get combo => _combo;
  int get maxCombo => _maxCombo;
  int get total => map.judgements;
  int get judged => _judged;
  bool get done => _judged >= total;
  int count(Judge judge) => _counts[judge]!;

  /// 0..1, the share of judgements already resolved.
  double get progress => total == 0 ? 1 : _judged / total;

  /// The hold a finger is on, so the page can draw how far it has been kept.
  int get holdingIndex => _holding;
  int get holdingFrom => _holdFrom;

  int get accuracyBp {
    if (total == 0) return 0;
    return (_weight * 10000 / (total * 100)).round();
  }

  String get grade {
    final acc = accuracyBp;
    if (acc >= 9900) return 'SS';
    if (acc >= 9500) return 'S';
    if (acc >= 9000) return 'A';
    if (acc >= 8000) return 'B';
    if (acc >= 7000) return 'C';
    return 'D';
  }

  /// Whether [index] was resolved, and how.
  Judge? stateOf(int index) {
    if (index < 0 || index >= _states.length) return null;
    final state = _states[index];
    if (state == 0) return null;
    return Judge.values[state - 1];
  }

  /// Does [x] sit on this note? Holds and slides are 20% wider than taps, and a
  /// hold being kept forgives [kHoldSlack] more.
  bool covers(BeatNote note, double x, {double slack = 0}) {
    final half = note.kind == BeatKind.tap
        ? kNoteWidth * 0.5
        : kNoteWidth * kWideHalf;
    return (note.x - x).abs() <= half + kReach + slack;
  }

  /// A finger landed at [x] across the field (0..1). A tap gets judged, a hold
  /// gets its head judged and starts being kept; slides never take a head
  /// press. Null when nothing was close enough (a stray tap costs nothing).
  Hit? tap(double x, int nowMs) {
    BeatNote? best;
    var bestIndex = -1;
    var bestDelta = 1 << 30;
    for (var i = _scan; i < map.notes.length; i++) {
      final note = map.notes[i];
      final delta = note.atMs - nowMs;
      if (delta > kGoodMs + kEarlySlackMs + 40) break;
      if (_states[i] != 0) continue;
      if (note.isSlide) continue;
      // The hold already being kept must not take a second finger's press that
      // was meant for the next note.
      if (i == _holding) continue;
      if (delta < -kGoodMs || delta > kGoodMs + kEarlySlackMs) continue;
      if (!covers(note, x)) continue;
      final distance = delta.abs();
      if (distance < bestDelta) {
        bestDelta = distance;
        best = note;
        bestIndex = i;
      }
    }
    if (best == null) return null;
    final ad = bestDelta;
    final judge = ad <= kPerfectMs
        ? Judge.perfect
        : ad <= kGreatMs
        ? Judge.great
        : Judge.good;
    _states[bestIndex] = judge.index + 1;
    _resolve(
      judge,
      judge == Judge.perfect
          ? _perfect
          : judge == Judge.great
          ? _great
          : _good,
    );
    if (best.isHold) {
      _holding = bestIndex;
      _holdFrom = nowMs;
    }
    return Hit(bestIndex, judge, nowMs, best.x);
  }

  /// Called on every frame with the field positions the fingers are resting on.
  /// Judges slides swept by a resting finger, closes the hold being kept (its
  /// tail is perfect when it runs out, or forgiven when it is let go in the
  /// last good window), and marks everything whose window has fully passed.
  List<Hit> tick(int nowMs, [List<double> fingers = const <double>[]]) {
    final out = <Hit>[];
    for (var i = _scan; i < map.notes.length; i++) {
      final note = map.notes[i];
      if (note.atMs - kGreatMs > nowMs) break;
      if (_states[i] != 0 || !note.isSlide) continue;
      var swept = false;
      for (final x in fingers) {
        if (covers(note, x)) {
          swept = true;
          break;
        }
      }
      if (!swept) continue;
      _states[i] = Judge.perfect.index + 1;
      _resolve(Judge.perfect, _perfect);
      out.add(Hit(i, Judge.perfect, nowMs, note.x));
    }

    final keeping = _holding;
    if (keeping >= 0) {
      final note = map.notes[keeping];
      final end = note.endMs;
      if (nowMs >= end) {
        _closeHold(note, keeping, out, nowMs, true);
      } else {
        var held = false;
        for (final x in fingers) {
          if (covers(note, x, slack: kHoldSlack)) {
            held = true;
            break;
          }
        }
        if (!held) {
          // Let go early: the last good window still counts, as in the
          // original; anything sooner breaks the note.
          _closeHold(note, keeping, out, nowMs, nowMs >= end - kGoodMs);
        }
      }
    }

    while (_scan < map.notes.length &&
        map.notes[_scan].atMs + kGoodMs < nowMs) {
      final i = _scan++;
      if (_states[i] != 0) continue;
      final note = map.notes[i];
      _states[i] = _missed.index + 1;
      _resolve(_missed, 0);
      out.add(Hit(i, _missed, nowMs, note.x));
      if (note.isHold) {
        // A hold that was never pressed loses its tail too: one judgement for
        // the head and one for the tail, as the original counts both.
        _resolve(_missed, 0);
        out.add(Hit(i, _missed, nowMs, note.x, tail: true));
      }
    }
    return out;
  }

  /// Everything still open at [nowMs] is settled, for the end of the run.
  List<Hit> advance(int nowMs) => tick(nowMs);

  void _closeHold(
    BeatNote note,
    int index,
    List<Hit> out,
    int nowMs,
    bool ok,
  ) {
    _holding = -1;
    final judge = ok ? Judge.perfect : _missed;
    _resolve(judge, ok ? _perfect : 0);
    out.add(Hit(index, judge, nowMs, note.x, tail: true));
  }

  void _resolve(Judge judge, int base) {
    _judged++;
    _counts[judge] = _counts[judge]! + 1;
    if (judge == _missed) {
      _combo = 0;
      return;
    }
    _weight += switch (judge) {
      Judge.perfect => 100,
      Judge.great => 70,
      Judge.good => 40,
      Judge.miss => 0,
    };
    _combo++;
    _maxCombo = math.max(_maxCombo, _combo);
    _score += base + math.min(_combo, _comboCap) * _comboStep;
  }
}
