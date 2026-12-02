import 'package:flutter_test/flutter_test.dart';
import 'package:mygo_flutter/game/beatmap.dart';
import 'package:mygo_flutter/game/run.dart';

Beatmap mapWith(List<BeatNote> notes) => Beatmap(
  notes: notes,
  durationMs: 30000,
  fallMs: 1500,
  fromLyrics: false,
);

Beatmap twoNotes() => mapWith(const <BeatNote>[
  BeatNote(10000, 0.3),
  BeatNote(12000, 0.7),
]);

Beatmap holdMap() => mapWith(const <BeatNote>[
  BeatNote(10000, 0.3, kind: BeatKind.hold, holdMs: 800),
  BeatNote(13000, 0.6),
]);

void main() {
  test('a hit on the line is perfect and starts the combo', () {
    final run = GameRun(twoNotes());
    final hit = run.tap(0.3, 10000);
    expect(hit, isNotNull);
    expect(hit!.judge, Judge.perfect);
    expect(hit.x, 0.3);
    expect(run.combo, 1);
    // 1000 for the note plus 2 for the first combo step.
    expect(run.score, 1002);
    expect(run.judged, 1);
  });

  test('early and late hits slide from great to good', () {
    final early = GameRun(twoNotes());
    expect(early.tap(0.3, 10000 - 100)!.judge, Judge.great);
    final late = GameRun(twoNotes());
    expect(late.tap(0.3, 10000 + 150)!.judge, Judge.good);
    // OPUS's windows are symmetrical: 50 ms early is exactly as perfect as
    // 50 ms late, and there is no extra allowance on the early side.
    final edge = GameRun(twoNotes());
    expect(edge.tap(0.3, 10000 - 50)!.judge, Judge.perfect);
    final past = GameRun(twoNotes());
    expect(past.tap(0.3, 10000 - 151), isNull);
  });

  test('a tap outside the window is ignored, not a miss', () {
    final run = GameRun(twoNotes());
    expect(run.tap(0.3, 9000), isNull);
    expect(run.judged, 0);
    expect(run.score, 0);
  });

  test('a tap across the field does not steal a note it is not on', () {
    final run = GameRun(twoNotes());
    expect(run.tap(0.85, 10000), isNull);
    // The edge of the note's own body still counts.
    expect(run.tap(0.3 + kNoteWidth / 2 + 0.01, 10000)!.judge, Judge.perfect);
  });

  test('a note past its window is a miss and breaks the combo', () {
    final run = GameRun(twoNotes());
    run.tap(0.3, 10000);
    final misses = run.advance(12000 + kGoodMs + 1);
    expect(misses.single.judge, Judge.miss);
    expect(misses.single.x, 0.7);
    expect(run.combo, 0);
    expect(run.maxCombo, 1);
    expect(run.count(Judge.miss), 1);
  });

  test('accuracy and grade follow the judgements', () {
    final run = GameRun(twoNotes());
    run.tap(0.3, 10000);
    run.tap(0.7, 12000 + 100);
    expect(run.accuracyBp, 8500);
    expect(run.grade, 'B');
    expect(run.done, isTrue);
  });

  /* --------------------------------------------------------------- holds -- */

  test('a hold scores its head, then its tail when the finger stays', () {
    final run = GameRun(holdMap());
    expect(run.total, 3); // two notes, one of them a hold
    final head = run.tap(0.3, 10000);
    expect(head!.judge, Judge.perfect);
    expect(run.holdingIndex, 0);
    expect(run.judged, 1);

    final tail = run.tick(10800, <double>[0.31]);
    expect(tail.single.tail, isTrue);
    expect(tail.single.judge, Judge.perfect);
    expect(tail.single.x, 0.3);
    expect(run.judged, 2);
    expect(run.combo, 2);
    expect(run.maxCombo, 2);
  });

  test('a hold kept with a drifting thumb still finishes', () {
    final run = GameRun(holdMap());
    run.tap(0.3, 10000);
    // A little outside the body but inside the hold's slack: still held.
    final tail = run.tick(10800, <double>[0.3 + kNoteWidth / 2 + 0.1]);
    expect(tail.single.judge, Judge.perfect);
    expect(run.count(Judge.miss), 0);
  });

  test('letting a hold go early breaks it, and the combo', () {
    final run = GameRun(holdMap());
    run.tap(0.3, 10000);
    final tail = run.tick(10400, const <double>[]);
    expect(tail.single.judge, Judge.miss);
    expect(run.combo, 0);
    expect(run.judged, 2);
    expect(run.total, 3);
  });

  test('letting go inside the last good window still counts', () {
    final run = GameRun(holdMap());
    run.tap(0.3, 10000);
    final tail = run.tick(10800 - kGoodMs + 1, const <double>[]);
    expect(tail.single.judge, Judge.perfect);
  });

  test('a hold nobody pressed loses its head and its tail', () {
    final run = GameRun(holdMap());
    final misses = run.tick(10000 + kGoodMs + 1, const <double>[]);
    expect(misses.length, 2);
    expect(misses.every((h) => h.judge == Judge.miss), isTrue);
    expect(misses.last.tail, isTrue);
    expect(run.judged, 2);
    expect(run.combo, 0);
  });

  /* -------------------------------------------------------------- slides -- */

  test('a slide needs no head press: a finger resting on it fires it', () {
    final run = GameRun(
      mapWith(const <BeatNote>[
        BeatNote(10000, 0.4, kind: BeatKind.slide),
        BeatNote(11000, 0.4),
      ]),
    );
    // Pressing it does not judge it — there is no head to press.
    expect(run.tap(0.4, 10000), isNull);
    expect(run.judged, 0);

    final swept = run.tick(10000, <double>[0.4]);
    expect(swept.single.judge, Judge.perfect);
    expect(run.judged, 1);
  });

  test('one held finger sweeps a whole run of slides', () {
    final run = GameRun(
      mapWith(const <BeatNote>[
        BeatNote(10000, 0.4, kind: BeatKind.slide),
        BeatNote(10150, 0.42, kind: BeatKind.slide),
        BeatNote(10300, 0.44, kind: BeatKind.slide),
      ]),
    );
    expect(run.tick(10000, <double>[0.4]).length, 1);
    // The finger stays down and the next slides come to it.
    final rest = run.tick(10300, <double>[0.42]);
    expect(rest.length, 2);
    expect(run.combo, 3);
    expect(run.done, isTrue);
  });

  test('a slide nobody is touching is a miss', () {
    final run = GameRun(
      mapWith(const <BeatNote>[
        BeatNote(10000, 0.4, kind: BeatKind.slide),
        BeatNote(11000, 0.4),
      ]),
    );
    expect(run.tick(10000, <double>[0.9]), isEmpty);
    final misses = run.tick(10000 + kGoodMs + 1, const <double>[]);
    expect(misses.single.judge, Judge.miss);
  });
}
