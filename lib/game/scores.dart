/// One best score per song, kept on the phone. Score decides the record, then
/// accuracy, then combo, so a run that hits more notes but scores the same is
/// still the better run. Nothing is sent anywhere.
library;

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class GameScore {
  const GameScore({
    this.score = 0,
    this.maxCombo = 0,
    this.accuracyBp = 0,
    this.plays = 0,
  });

  final int score;
  final int maxCombo;

  /// Accuracy in basis points, 10000 = every note perfect.
  final int accuracyBp;

  final int plays;

  bool beats(GameScore other) {
    if (score != other.score) return score > other.score;
    if (accuracyBp != other.accuracyBp) return accuracyBp > other.accuracyBp;
    return maxCombo > other.maxCombo;
  }

  Map<String, Object?> toJson() => <String, Object?>{
    's': score,
    'c': maxCombo,
    'a': accuracyBp,
    'p': plays,
  };

  static GameScore fromJson(Map<String, Object?> json) => GameScore(
    score: (json['s'] as num?)?.toInt() ?? 0,
    maxCombo: (json['c'] as num?)?.toInt() ?? 0,
    accuracyBp: (json['a'] as num?)?.toInt() ?? 0,
    plays: (json['p'] as num?)?.toInt() ?? 0,
  );
}

class ScoreBook {
  static const String _key = 'mygo.game.scores';

  static Future<Map<String, GameScore>> _all() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null || raw.isEmpty) return <String, GameScore>{};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return <String, GameScore>{};
      final out = <String, GameScore>{};
      for (final entry in decoded.entries) {
        final value = entry.value;
        if (value is Map) {
          out[entry.key.toString()] = GameScore.fromJson(
            value.cast<String, Object?>(),
          );
        }
      }
      return out;
    } catch (_) {
      // A corrupt sheet must not keep the game from opening.
      return <String, GameScore>{};
    }
  }

  static Future<GameScore> best(String trackId) async {
    if (trackId.isEmpty) return const GameScore();
    final all = await _all();
    return all[trackId] ?? const GameScore();
  }

  /// Records a finished run and returns the best score after it — the run
  /// itself when it beat the old record, the old record otherwise.
  static Future<GameScore> submit(
    String trackId, {
    required int score,
    required int combo,
    required int accuracyBp,
  }) async {
    final run = GameScore(
      score: score,
      maxCombo: combo,
      accuracyBp: accuracyBp,
    );
    if (trackId.isEmpty) return run;
    final all = await _all();
    final previous = all[trackId];
    final best = previous == null || run.beats(previous) ? run : previous;
    all[trackId] = GameScore(
      score: best.score,
      maxCombo: best.maxCombo,
      accuracyBp: best.accuracyBp,
      plays: (previous?.plays ?? 0) + 1,
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key,
      jsonEncode(<String, Object?>{
        for (final entry in all.entries) entry.key: entry.value.toJson(),
      }),
    );
    return all[trackId]!;
  }
}
