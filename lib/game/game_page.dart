/// The game mode screen: notes fall from the top edge onto a line near the
/// bottom, each at its own x across the field — the pitch decides the position,
/// the finger has to meet it there. The cover's own hue is the ground. Four
/// tiers pick the chart density and fall speed (中等 is the default), the score
/// is kept per song and tier, and every connected note ticks like OPUS. The
/// song clock is the player's own position, so chart and music cannot drift.
library;

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../data/api.dart';
import '../data/lyrics.dart';
import '../data/models.dart';
import '../data/onsets.dart';
import '../data/paths.dart';
import '../data/platform.dart';
import '../data/settings.dart';
import '../features/player/player_controller.dart';
import '../theme/cover_palette.dart';
import '../theme/cover_skin.dart';
import '../theme/tokens.dart';
import 'beatmap.dart';
import 'run.dart';
import 'scores.dart';

const Map<Judge, Color> _judgeColors = <Judge, Color>{
  Judge.perfect: Color(0xFFFFE3A8),
  Judge.great: Color(0xFF9FE3FF),
  Judge.good: Color(0xFFC6B3FF),
  Judge.miss: Color(0xFFFF7D7D),
};

const Map<Judge, String> _judgeLabels = <Judge, String>{
  Judge.perfect: 'PERFECT',
  Judge.great: 'GREAT',
  Judge.good: 'GOOD',
  Judge.miss: 'MISS',
};

class GamePage extends StatefulWidget {
  const GamePage({
    super.key,
    required this.player,
    required this.track,
    required this.api,
    required this.onClose,
    this.lyricsLoader,
    this.onsets = const NativeOnsetReader(),
  });

  final PlayerController player;
  final Track track;
  final Api api;
  final VoidCallback onClose;

  /// Tests hand in a fixed lyric sheet; the app leaves this null and asks the
  /// API with a short timeout.
  final Future<Lyrics?> Function()? lyricsLoader;

  /// Where the chart's attacks come from. Android decodes the song; tests hand
  /// in a fixed list so the chart never depends on a device.
  final OnsetReader onsets;

  @override
  State<GamePage> createState() => _GamePageState();
}

class _GamePageState extends State<GamePage> with WidgetsBindingObserver {
  CoverSkin _skin = CoverSkin(
    colors: CoverColors.fallback,
    topLight: false,
    provider: null,
  );
  Beatmap? _map;
  GameRun? _run;
  GameScore _best = const GameScore();
  GameScore _bestBefore = const GameScore();

  /// The chart tier, and everything the chart was read from, so changing tier
  /// rebuilds the chart without decoding the song again.
  GameLevel _level = _savedLevel();
  int _durationMs = 180000;
  Lyrics? _sheet;
  OnsetRead _read = OnsetRead.none;

  /// False while the chart is being built or the run has ended.
  bool _playing = false;
  bool _result = false;
  bool _paused = false;
  bool _finishing = false;
  bool _newRecord = false;

  final List<_Fx> _fx = <_Fx>[];
  Judge? _lastJudge;
  int _lastJudgeAt = 0;

  /// Where each finger is resting, by pointer id. Slides fire off any finger
  /// already on the field and holds need one to stay on them, so the page
  /// tracks the fingers themselves, not just the presses.
  final Map<int, double> _fingers = <int, double>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    PlatformBridge.prepareTapSound();
    _skin = CoverSkinStore.cached(widget.track.cover, widget.track.name);
    // The chart owns the song for the length of the run: the queue must not
    // advance underneath it when the track ends.
    widget.player.holdAtEnd = true;
    widget.player.position.addListener(_onClock);
    _prepare();
    _loadSkin();
  }

  @override
  void dispose() {
    widget.player.position.removeListener(_onClock);
    widget.player.holdAtEnd = false;
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused && _playing) {
      // Leaving the app would otherwise keep the song running while no thumb
      // can reach the field; pause and show a resume gate instead. The fingers
      // go with it, or a hold would read as still being kept on return.
      _player.pause();
      _fingers.clear();
      setState(() => _paused = true);
    }
  }

  PlayerController get _player => widget.player;

  static GameLevel _savedLevel() {
    final index = SettingsStore.gameLevel;
    return GameLevel.values[
        index >= 0 && index < GameLevel.values.length ? index : 0];
  }

  String get _scoreKey => _level == GameLevel.expert
      ? widget.track.id
      : '${widget.track.id}#${_level.name}';

  /// The chart for the current tier. OPUS builds both of them on the device
  /// from one read of the song; only a file the decoder refused falls back to
  /// lyrics or a tempo grid, and then both tiers share that chart.
  Beatmap _chart() {
    final native = _level == GameLevel.expert ? _read.expert : _read.veteran;
    if (native.length >= 20) {
      return chartBeatmap(
        trackId: _key,
        durationMs: _durationMs,
        notes: native,
      );
    }
    return buildBeatmap(
      trackId: _key,
      durationMs: _durationMs,
      lyrics: _sheet,
      onsets: _read.notes,
      env: _read.env,
      envRate: _read.envRate,
    );
  }

  Future<void> _loadSkin() async {
    final skin = await CoverSkinStore.load(
      widget.track.cover,
      widget.track.name,
    );
    if (!mounted) return;
    setState(() => _skin = skin);
  }

  Future<void> _prepare() async {
    final duration = _player.duration.value > 0
        ? _player.duration.value
        : (widget.track.ms > 0 ? widget.track.ms : 180000);
    // The timed lyrics and the attacks in the file itself, asked at once.
    final (lyrics, read) = await (
      _lyrics(),
      _listened(duration),
    ).wait;
    if (!mounted) return;
    _durationMs = duration;
    _sheet = lyrics;
    _read = read;
    final best = await _bestScore();
    if (!mounted) return;
    final map = _chart();
    setState(() {
      _best = best;
      _bestBefore = best;
      _map = map;
      _run = GameRun(map);
      _playing = true;
      _paused = false;
    });
    _begin();
  }

  String get _key =>
      widget.track.id.isEmpty ? widget.track.name : widget.track.id;

  Future<GameScore> _bestScore() async {
    try {
      return await ScoreBook.best(_scoreKey);
    } catch (_) {
      return const GameScore();
    }
  }

  /// The attacks in the song, from the very file the player is reading. A
  /// stream that cannot be decoded, or a phone without the decoder, answers
  /// with nothing and the chart falls back to lyrics or tempo.
  Future<OnsetRead> _listened(int durationMs) async {
    final maxMs = durationMs - 1500;
    final local = _player.localFile;
    if (local != null && local.isNotEmpty) {
      return widget.onsets.read(_key, source: local, maxMs: maxMs);
    }
    final stream = _player.streamUrl;
    if (stream == null || stream.isEmpty) return OnsetRead.none;
    // The chart reads a lossy copy off the disk rather than the player's own
    // stream: the platform extractor takes half a minute to walk a four-minute
    // song off the CDN, and a lossless stream is an alac this phone's decoder
    // refuses outright.
    final id = widget.track.id;
    final copy = id.isEmpty || widget.track.cloud
        ? null
        : File('${AppPaths.cache}/chart/$id.mp3');
    if (copy != null) {
      final heard = await _heardFrom(copy, maxMs);
      if (heard != null && heard.notes.length >= 24) return heard;
    }
    return widget.onsets.read(
      _key,
      source: stream,
      headers: _player.streamHeaders,
      maxMs: maxMs,
    );
  }

  /// The lossy copy of the song, fetched once and heard off the disk. Null when
  /// the copy cannot be had, so the caller falls back to the stream.
  Future<OnsetRead?> _heardFrom(File copy, int maxMs) async {
    try {
      if (!await copy.exists() || await copy.length() < 100000) {
        final lossy = await widget.api
            .songUrl(widget.track.id, level: 'standard', encodeType: 'mp3')
            .timeout(const Duration(seconds: 4));
        if (lossy == null || lossy.url.isEmpty) return null;
        await copy.parent.create(recursive: true);
        // A download that runs out of time leaves half a file behind, and half
        // a file is half a chart: drop it rather than let it be read as the
        // whole song.
        final ok = await widget.api
            .download(lossy.url, copy, headers: _player.streamHeaders)
            .timeout(
              const Duration(seconds: 40),
              onTimeout: () => false,
            );
        if (!ok || await copy.length() < 100000) {
          await copy.delete().then((_) {}, onError: (_) {});
          return null;
        }
      }
      final read = await widget.onsets.read(
        _key,
        source: copy.path,
        maxMs: maxMs,
      );
      // The chart is what the game keeps, not the audio it was read from.
      if (read.notes.length >= 24) {
        unawaited(copy.delete().then((_) {}, onError: (_) {}));
        return read;
      }
      await copy.delete().then((_) {}, onError: (_) {});
    } catch (_) {
      // A failed copy only costs the stream fallback.
      await copy.delete().then((_) {}, onError: (_) {});
    }
    return null;
  }

  Future<Lyrics?> _lyrics() async {
    final injected = widget.lyricsLoader;
    if (injected != null) return injected();
    if (widget.track.id.isEmpty) return null;
    try {
      // A slow lyric fetch must not hold the game hostage: the tempo chart is
      // always a valid fallback.
      return await widget.api
          .lyrics(widget.track.id)
          .timeout(const Duration(milliseconds: 2500));
    } catch (_) {
      return null;
    }
  }

  void _begin() {
    // The page can open under a finger that is already down (tapping the game
    // button, or a song that starts the game): that finger's up goes to the
    // page it started on, so it would sit on the field for the whole run and
    // fire every slide by itself. Start from no fingers at all.
    _fingers.clear();
    _player.seek(0);
    if (!_player.now) _player.toggle();
  }

  int get _endMs {
    final map = _map;
    if (map == null) return 0;
    // A hold keeps scoring until its tail, so the run cannot end before that.
    final tail = map.notes.isEmpty ? map.durationMs : map.notes.last.endMs + 1500;
    return math.min(map.durationMs - 400, tail);
  }

  void _onClock() {
    if (!_playing || _paused || _finishing) return;
    final run = _run;
    if (run == null) return;
    final now = _player.position.value;
    final hits = run.tick(now, _fingers.values.toList());
    if (hits.isNotEmpty) {
      for (final hit in hits) {
        _fx.add(_Fx(hit.x, hit.judge, hit.atMs, tail: hit.tail));
        _lastJudge = hit.judge;
        _lastJudgeAt = now;
        // The key sound is the one OPUS has: it lands on the press, not in the
        // frame, so the player hears when the note connects.
        if (hit.judge != Judge.miss) PlatformBridge.tapSound();
      }
      setState(() {});
    }
    if (now >= _endMs) _finish();
  }

  Future<void> _finish() async {
    if (_finishing || _run == null) return;
    _finishing = true;
    final run = _run!;
    run.tick(math.max(_player.position.value, _endMs), _fingers.values.toList());
    if (mounted) setState(() => _playing = false);
    final record = await ScoreBook.submit(
      _scoreKey,
      score: run.score,
      combo: run.maxCombo,
      accuracyBp: run.accuracyBp,
    );
    if (!mounted) return;
    setState(() {
      _newRecord = run.score > _bestBefore.score;
      _best = record;
      _result = true;
      _playing = false;
    });
  }

  void _tap(double x) {
    if (_result) return;
    if (_paused) {
      _player.toggle();
      _fingers.clear();
      setState(() => _paused = false);
      return;
    }
    if (!_playing) return;
    final run = _run;
    if (run == null) return;
    final hit = run.tap(x, _player.position.value);
    if (hit == null) {
      HapticFeedback.selectionClick();
      return;
    }
    _fx.add(_Fx(hit.x, hit.judge, hit.atMs));
    _lastJudge = hit.judge;
    _lastJudgeAt = hit.atMs;
    if (hit.judge != Judge.miss) PlatformBridge.tapSound();
    if (hit.judge == Judge.perfect) {
      HapticFeedback.mediumImpact();
    } else {
      HapticFeedback.lightImpact();
    }
    setState(() {});
  }

  void _restart() {
    final map = _map;
    if (map == null) return;
    _fingers.clear();
    setState(() {
      _run = GameRun(map);
      _fx.clear();
      _lastJudge = null;
      _result = false;
      _finishing = false;
      _newRecord = false;
      _playing = true;
      _paused = false;
    });
    _begin();
  }

  /// Changing tier rebuilds the chart from the attacks already read and starts
  /// the song over: OPUS picks the chart first, then plays it.
  void _pickLevel(GameLevel level) {
    if (level == _level) return;
    unawaited(SettingsStore.saveGameLevel(level.index));
    _level = level;
    if (_map == null) {
      setState(() {});
      return;
    }
    final map = _chart();
    _fingers.clear();
    setState(() {
      _map = map;
      _run = GameRun(map);
      _best = const GameScore();
      _bestBefore = const GameScore();
      _fx.clear();
      _lastJudge = null;
      _result = false;
      _finishing = false;
      _newRecord = false;
      _playing = true;
      _paused = false;
    });
    unawaited(
      _bestScore().then((best) {
        if (!mounted) return;
        setState(() {
          _best = best;
          _bestBefore = best;
        });
      }),
    );
    _begin();
  }

  void _close() {
    if (_playing) _player.saveState();
    widget.onClose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final pad = MediaQuery.paddingOf(context);
    final lineY = size.height - math.max(pad.bottom + 104, 112.0);
    final map = _map;
    final run = _run;
    final deep = _deep(_skin.colors);

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        // The cover's colour, pushed dark enough for white notes to read.
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: <Color>[
                _tone(deep, 0.16, 0.52),
                _tone(deep, 0.24, 0.60),
                _tone(deep, 0.11, 0.46),
              ],
              stops: const <double>[0, 0.55, 1],
            ),
          ),
        ),
        if (_skin.provider != null)
          Positioned.fill(
            child: Opacity(
              opacity: 0.16,
              child: ImageFiltered(
                imageFilter: ui.ImageFilter.blur(sigmaX: 44, sigmaY: 44),
                child: Image(
                  image: _skin.provider!,
                  fit: BoxFit.cover,
                  alignment: Alignment.center,
                ),
              ),
            ),
          ),
        Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(painter: _VignettePainter(deep)),
          ),
        ),
        // The chart is read off the song's own audio, so the first run of a
        // track waits a moment: say so instead of showing an empty field.
        if (map == null)
          const Positioned.fill(
            child: IgnorePointer(
              child: Align(
                alignment: Alignment(0, -0.2),
                child: Text(
                  '正在听这首歌的音轨…',
                  style: TextStyle(
                    color: Color(0x8CFFFFFF),
                    fontSize: 14,
                    letterSpacing: 1.4,
                  ),
                ),
              ),
            ),
          ),
        if (map != null && run != null)
          Positioned.fill(
            child: CustomPaint(
              painter: _FieldPainter(
                position: _player.position,
                map: map,
                run: run,
                lineY: lineY,
                accent: _tone(deep, 0.72, 0.55),
                fx: _fx,
                judge: _lastJudge,
                judgeAt: _lastJudgeAt,
              ),
            ),
          ),

        // Raw pointers, so several thumbs can land at once; the x the finger
        // touched is what decides which note it meant, and a finger that stays
        // down keeps firing slides and holding holds.
        Positioned.fill(
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (event) {
              final x = event.localPosition.dx / size.width;
              _fingers[event.pointer] = x;
              _tap(x);
            },
            onPointerMove: (event) {
              if (_fingers.containsKey(event.pointer)) {
                _fingers[event.pointer] =
                    event.localPosition.dx / size.width;
              }
            },
            onPointerUp: (event) {
              _fingers.remove(event.pointer);
            },
            onPointerCancel: (event) {
              _fingers.remove(event.pointer);
            },
          ),
        ),

        Positioned(
          top: pad.top + 8,
          left: 14,
          child: _RoundButton(label: '×', onTap: _close),
        ),
        Positioned(
          top: pad.top + 8,
          right: 18,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              Text(
                '最高分',
                style: tokText(9.5, color: const Color(0x80FFFFFF)),
              ),
              const SizedBox(height: 1),
              Text(
                '${_best.score}',
                style: tokText(
                  13,
                  weight: FontWeight.w600,
                  color: const Color(0xD9FFFFFF),
                ).copyWith(
                  fontFeatures: const <ui.FontFeature>[
                    ui.FontFeature.tabularFigures(),
                  ],
                ),
              ),
            ],
          ),
        ),
        Positioned(
          top: pad.top + 8,
          left: 0,
          right: 0,
          child: IgnorePointer(
            child: Column(
              children: <Widget>[
                Text(
                  widget.track.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: tokText(11, color: const Color(0x8CFFFFFF)).copyWith(
                    shadows: const <Shadow>[
                      Shadow(color: Color(0x66000000), blurRadius: 6),
                    ],
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  map == null ? '—' : '${run!.score}',
                  style: tokText(
                    30,
                    weight: FontWeight.w800,
                    color: const Color(0xFFFFFFFF),
                  ).copyWith(
                    fontFeatures: const <ui.FontFeature>[
                      ui.FontFeature.tabularFigures(),
                    ],
                    shadows: const <Shadow>[
                      Shadow(
                        color: Color(0x99000000),
                        blurRadius: 12,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),

        Positioned(
          top: pad.top + 66,
          left: 0,
          right: 0,
          child: Center(
            child: _LevelPicker(level: _level, onPick: _pickLevel),
          ),
        ),

        if (_paused)
          Positioned.fill(
            child: ColoredBox(
              color: const Color(0x99000000),
              child: const Center(
                child: Text(
                  '已暂停 · 点一下继续',
                  style: TextStyle(
                    color: Color(0xFFFFFFFF),
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),

        if (_result) _resultSheet(deep),
      ],
    );
  }

  Widget _resultSheet(Color deep) {
    final run = _run!;
    final size = MediaQuery.sizeOf(context);
    return Positioned.fill(
      child: ColoredBox(
        color: const Color(0x9E000000),
        child: Center(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
              child: Container(
                width: math.min(size.width - 56, 330),
                decoration: BoxDecoration(
                  color: const Color(0x66141418),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: const Color(0x24FFFFFF),
                    width: 0.8,
                  ),
                ),
                padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Text(
                          run.grade,
                          style: tokText(
                            30,
                            weight: FontWeight.w800,
                            color: _tone(deep, 0.86, 0.5),
                          ),
                        ),
                        if (_newRecord) ...<Widget>[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0x33FF6B8A),
                              borderRadius: BorderRadius.circular(50),
                            ),
                            child: Text(
                              '新纪录',
                              style: tokText(
                                10,
                                weight: FontWeight.w700,
                                color: const Color(0xFFFFB7C4),
                              ),
                            ),
                          ),
                        ],
                        const Spacer(),
                        Text(
                          '${_level.label}难度',
                          style: tokText(10.5, color: const Color(0x80FFFFFF)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '${run.score}',
                        style: tokText(
                          38,
                          weight: FontWeight.w800,
                          color: const Color(0xFFFFFFFF),
                        ).copyWith(
                          fontFeatures: const <ui.FontFeature>[
                            ui.FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    _resultRow('最大连击', '${run.maxCombo}'),
                    _resultRow(
                      '准确率',
                      '${(run.accuracyBp / 100).toStringAsFixed(1)}%',
                    ),
                    _resultRow(
                      '最高分',
                      '${_best.score}',
                    ),
                    const SizedBox(height: 16),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _restart,
                      child: Container(
                        height: 44,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: Tok.red,
                          borderRadius: BorderRadius.circular(50),
                        ),
                        child: Text(
                          '再来一局',
                          style: tokText(
                            14,
                            weight: FontWeight.w600,
                            color: const Color(0xFFFFFFFF),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _close,
                      child: SizedBox(
                        height: 40,
                        child: Center(
                          child: Text(
                            '返回',
                            style: tokText(
                              13,
                              weight: FontWeight.w500,
                              color: const Color(0xB3FFFFFF),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _resultRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Row(
        children: <Widget>[
          Text(label, style: tokText(12, color: const Color(0x99FFFFFF))),
          const Spacer(),
          Text(
            value,
            style:
                tokText(
                  12.5,
                  weight: FontWeight.w600,
                  color: const Color(0xE6FFFFFF),
                ).copyWith(
                  fontFeatures: const <ui.FontFeature>[
                    ui.FontFeature.tabularFigures(),
                  ],
                ),
          ),
        ],
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        width: 38,
        height: 38,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: const Color(0x1FFFFFFF),
          shape: BoxShape.circle,
          border: Border.all(color: const Color(0x2EFFFFFF), width: 0.8),
        ),
        child: Text(
          label,
          style: const TextStyle(
            color: Color(0xE6FFFFFF),
            fontSize: 19,
            fontWeight: FontWeight.w400,
            height: 1.1,
          ),
        ),
      ),
    );
  }
}

/* --------------------------------------------------------------- painter -- */

/// The tier picker OPUS puts above the field: four chips, the chosen one filled
/// with the app's red so it reads at a glance while notes are falling behind it.
class _LevelPicker extends StatelessWidget {
  const _LevelPicker({required this.level, required this.onPick});

  final GameLevel level;
  final ValueChanged<GameLevel> onPick;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: const Color(0x1FFFFFFF),
        borderRadius: BorderRadius.circular(50),
        border: Border.all(color: const Color(0x1FFFFFFF), width: 0.8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (final item in GameLevel.values)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onPick(item),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOut,
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: item == level
                      ? Tok.red.withValues(alpha: 0.9)
                      : const Color(0x00FFFFFF),
                  borderRadius: BorderRadius.circular(50),
                ),
                child: Text(
                  item.label,
                  style: tokText(
                    10.5,
                    weight: item == level ? FontWeight.w700 : FontWeight.w500,
                    color: item == level
                        ? const Color(0xFFFFFFFF)
                        : const Color(0x8CFFFFFF),
                    letterSpacing: 0.6,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Fx {
  const _Fx(this.x, this.judge, this.atMs, {this.tail = false});

  /// Where across the field the note sat, 0..1.
  final double x;
  final Judge judge;
  final int atMs;

  /// A hold's tail lands with a wider ring than its head.
  final bool tail;
}

class _FieldPainter extends CustomPainter {
  _FieldPainter({
    required this.position,
    required this.map,
    required this.run,
    required this.lineY,
    required this.accent,
    required this.fx,
    required this.judge,
    required this.judgeAt,
  }) : super(repaint: position);

  final ValueListenable<int> position;
  final Beatmap map;
  final GameRun run;
  final double lineY;
  final Color accent;
  final List<_Fx> fx;
  final Judge? judge;
  final int judgeAt;

  @override
  void paint(Canvas canvas, Size size) {
    final now = position.value;
    _line(canvas, now, size);
    _notes(canvas, now, size);
    _effects(canvas, now, size);
    _texts(canvas, size);
  }

  void _line(Canvas canvas, int now, Size size) {
    final x0 = kMargin * size.width - 10;
    final x1 = (1 - kMargin) * size.width + 10;
    final flash = _flash(now);
    if (flash > 0) {
      // The whole line lights up with the hit's colour for a moment.
      canvas.drawRect(
        Rect.fromLTRB(x0, lineY - 10, x1, lineY + 10),
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(x0, lineY),
            Offset(x1, lineY),
            <Color>[
              accent.withValues(alpha: 0),
              accent.withValues(alpha: 0.30 * flash),
              accent.withValues(alpha: 0),
            ],
            <double>[0, 0.5, 1],
          ),
      );
    }
    canvas.drawLine(
      Offset(x0, lineY),
      Offset(x1, lineY),
      Paint()
        ..color = const Color(0x66FFFFFF)
        ..strokeWidth = 1.6,
    );
  }

  /// The strongest hit flash on the line right now, 1 down to 0 over 320 ms.
  double _flash(int now) {
    var best = 0.0;
    for (final f in fx) {
      if (f.judge == Judge.miss) continue;
      final age = now - f.atMs;
      if (age < 0 || age > 320) continue;
      best = math.max(best, 1 - age / 320);
    }
    return best;
  }

  void _notes(Canvas canvas, int now, Size size) {
    final fall = map.fallMs.toDouble();
    final span = lineY + 40;
    final noteW = math.max(kNoteWidth * size.width, 34.0);
    final slideW = math.max(kSlideWidth * size.width, 26.0);
    // Only the notes between the top edge and a little under the line are
    // drawn, found by binary search on the sorted chart.
    final from = math.max(0, _firstAtOrAfter(now - 900));
    for (var i = from; i < map.notes.length; i++) {
      final note = map.notes[i];
      final head = (note.atMs - now).toDouble();
      if (head > fall) break;
      // A hold is on screen from its tail's arrival to its head's departure.
      final tail = (note.endMs - now).toDouble();
      if (note.isHold ? tail < -420 : head < -420) continue;
      final kept = run.holdingIndex == i;
      if (run.stateOf(i) != null && !kept) continue;

      final x = note.x * size.width;
      final width = note.isSlide ? slideW : noteW;

      if (note.isHold) {
        _hold(canvas, x, width, head, tail, fall, span, size, kept, now);
        continue;
      }

      final y = lineY - head / fall * span;
      final judged = head < 0;
      final body = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(x, y), width: width, height: 24),
        Radius.circular(note.isSlide ? 6 : 12),
      );
      canvas.drawRRect(
        body.inflate(2.5),
        Paint()..color = accent.withValues(alpha: judged ? 0.10 : 0.22),
      );
      if (note.isSlide) {
        // Slides are gold in the original, and there is no head press: they
        // read as a short bright bar with a hollow middle.
        canvas.drawRRect(
          body,
          Paint()..color = const Color(0xFFF7C873),
        );
        canvas.drawRRect(
          body.deflate(6),
          Paint()..color = const Color(0xFF7A5A1C),
        );
        continue;
      }
      canvas.drawRRect(
        body,
        Paint()
          ..color = const Color(0xFFFFFFFF)
          ..blendMode = BlendMode.srcOver,
      );
      // A thin accent core keeps stacked notes readable.
      canvas.drawRRect(
        body,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(0, y - 12),
            Offset(0, y + 12),
            <Color>[const Color(0x00FFFFFF), accent.withValues(alpha: 0.32)],
          ),
      );
    }
  }

  /// A hold is a bar from its head down to the line, plus its tail above: the
  /// finger keeps the bar lit, and the bar empties as the tail runs out.
  void _hold(
    Canvas canvas,
    double x,
    double width,
    double head,
    double tail,
    double fall,
    double span,
    Size size,
    bool kept,
    int now,
  ) {
    final headY = lineY - head / fall * span;
    final tailY = lineY - tail / fall * span;
    final top = math.min(headY, tailY);
    // The bar stops at the line: a hold that is being kept empties down to the
    // line, it never hangs under it.
    final bottom = math.min(headY, lineY);
    final height = math.max(bottom - top, 26.0);
    final barTop = bottom - height;
    final bar = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(x, bottom - height / 2),
        width: width,
        height: height,
      ),
      const Radius.circular(11),
    );
    canvas.drawRRect(
      bar.inflate(2.5),
      Paint()..color = accent.withValues(alpha: kept ? 0.55 : 0.24),
    );
    canvas.drawRRect(
      bar,
      Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: kept ? 1 : 0.9),
    );
    // The kept part: how much of the tail has already been held.
    if (kept) {
      final note = map.notes[run.holdingIndex];
      final from = math.max(note.atMs, run.holdingFrom);
      final done = ((now - from) / math.max(1, note.holdMs)).clamp(0.0, 1.0);
      final lit = RRect.fromRectAndRadius(
        Rect.fromLTRB(
          x - width / 2,
          barTop + height * (1 - done),
          x + width / 2,
          bottom,
        ),
        const Radius.circular(11),
      );
      canvas.drawRRect(
        lit,
        Paint()..color = const Color(0xFFFFD98A).withValues(alpha: 0.85),
      );
      canvas.drawCircle(
        Offset(x, lineY),
        math.max(width * 0.62, 22),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = const Color(0xFFFFD98A).withValues(alpha: 0.8),
      );
    }
  }

  int _firstAtOrAfter(int at) {
    var low = 0;
    var high = map.notes.length - 1;
    var found = map.notes.length;
    while (low <= high) {
      final mid = (low + high) >> 1;
      if (map.notes[mid].atMs >= at) {
        found = mid;
        high = mid - 1;
      } else {
        low = mid + 1;
      }
    }
    return found;
  }

  void _effects(Canvas canvas, int now, Size size) {
    for (final effect in fx) {
      final age = now - effect.atMs;
      if (age < 0 || age > 420) continue;
      final t = age / 420;
      final x = effect.x * size.width;
      final color = _judgeColors[effect.judge]!;
      final radius = effect.tail ? 26.0 : 18.0;
      canvas.drawCircle(
        Offset(x, lineY),
        radius + t * (effect.tail ? 58 : 40),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = (effect.tail ? 3 : 2) * (1 - t)
          ..color = color.withValues(alpha: (1 - t) * 0.75),
      );
      if (effect.judge == Judge.miss) continue;
      for (var i = 0; i < 5; i++) {
        final angle = (-math.pi * 0.9) + i * (math.pi * 0.45);
        final speed = 34.0 + i * 6;
        final distance = 12 + t * speed;
        canvas.drawCircle(
          Offset(
            x + math.cos(angle) * distance,
            lineY + math.sin(angle) * distance - t * 8,
          ),
          2.2 * (1 - t),
          Paint()..color = color.withValues(alpha: 1 - t),
        );
      }
    }
  }

  void _texts(Canvas canvas, Size size) {
    const white = Color(0xFFFFFFFF);
    final mid = size.width / 2;
    if (run.combo >= 3) {
      _drawText(
        canvas,
        '${run.combo}',
        Offset(mid, lineY - 196),
        36,
        white.withValues(alpha: 0.92),
        weight: FontWeight.w800,
        centered: true,
      );
      _drawText(
        canvas,
        'COMBO',
        Offset(mid, lineY - 166),
        10,
        white.withValues(alpha: 0.5),
        weight: FontWeight.w600,
        spacing: 2.4,
        centered: true,
      );
    }
    final judged = judge;
    if (judged != null && position.value - judgeAt < 760) {
      final age = position.value - judgeAt;
      final alpha = age > 520 ? (760 - age) / 240 : 1.0;
      _drawText(
        canvas,
        _judgeLabels[judged]!,
        Offset(mid, lineY - 104),
        15,
        _judgeColors[judged]!.withValues(alpha: alpha.clamp(0.0, 1.0)),
        weight: FontWeight.w700,
        spacing: 2,
        centered: true,
      );
    }
  }

  void _drawText(
    Canvas canvas,
    String text,
    Offset at,
    double size,
    Color color, {
    FontWeight weight = FontWeight.w600,
    double spacing = 0,
    bool centered = false,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: size,
          fontWeight: weight,
          color: color,
          letterSpacing: spacing,
          shadows: const <Shadow>[
            Shadow(color: Color(0x80000000), blurRadius: 10, offset: Offset(0, 2)),
          ],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(
      canvas,
      Offset(
        at.dx - (centered ? painter.width / 2 : 0),
        at.dy - painter.height / 2,
      ),
    );
  }

  @override
  bool shouldRepaint(_FieldPainter old) => true;
}

class _VignettePainter extends CustomPainter {
  const _VignettePainter(this.deep);

  final Color deep;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(size.width / 2, size.height * 0.42),
          size.height * 0.78,
          <Color>[const Color(0x00000000), const Color(0x66000000)],
          <double>[0.45, 1],
        ),
    );
    // A low accent haze behind the lanes, so the ground reads as the cover's
    // colour rather than a flat dark sheet.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(size.width / 2, size.height * 0.2),
          size.width * 0.75,
          <Color>[
            deep.withValues(alpha: 0.20),
            deep.withValues(alpha: 0),
          ],
          <double>[0, 1],
        ),
    );
  }

  @override
  bool shouldRepaint(_VignettePainter old) => old.deep != deep;
}

/* --------------------------------------------------------------- palette -- */

/// A cover's hue with the lightness and saturation the game needs: the page
/// palette is deliberately pastel, which is right for a white sheet and
/// unreadable behind white notes. [saturation] is a floor, so a vivid cover
/// keeps its punch and a pastel one still shows its hue.
Color _tone(Color from, double lightness, double saturation) {
  final hsl = HSLColor.fromColor(from);
  final visible = hsl.saturation < 0.06
      // A grey cover stays grey; no hue invented for it.
      ? 0.0
      : math.max(hsl.saturation, saturation).clamp(0.0, 0.66);
  return hsl
      .withLightness(lightness.clamp(0.0, 1.0))
      .withSaturation(visible)
      .toColor();
}

Color _deep(CoverColors colors) => colors.bg;
