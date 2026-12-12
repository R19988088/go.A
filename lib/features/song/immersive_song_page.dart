/// Level three, after the Salamander player's immersive Now Playing page: the
/// cover blown up and softened over the top half of the screen, the rest of the
/// page tinted with the colour the cover is made of, then the title, the hair-
/// thin progress line with its "无损" chip — and where that screen keeps its
/// transport, the song's own lyrics, line by line, word by word.
library;

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../data/format.dart';
import '../../data/lyrics.dart';
import '../../data/models.dart';
import '../../theme/cover_palette.dart';
import '../../theme/cover_skin.dart';
import '../../theme/tokens.dart';
import '../../widgets/glyphs.dart';
import '../player/player_controller.dart';

class ImmersiveSongPage extends StatefulWidget {
  const ImmersiveSongPage({
    super.key,
    required this.track,
    this.item,
    required this.player,
    required this.onBack,
    this.onMenu,
    this.onQueue,
  });

  final Track track;
  final Item? item;
  final PlayerController player;
  final VoidCallback onBack;
  final VoidCallback? onMenu;
  final VoidCallback? onQueue;

  @override
  State<ImmersiveSongPage> createState() => _ImmersiveSongPageState();
}

class _ImmersiveSongPageState extends State<ImmersiveSongPage> {
  late CoverSkin _skin;
  Lyrics? _lyrics;
  String _note = '正在载入歌词…';
  bool _liked = false;
  bool _showTrans = true;

  /// The artwork to draw: the collection's own cover when it has one (that is
  /// what the capsule shows), else whatever the track carries. An empty string
  /// from a synthetic item must not win over a real track cover.
  String? get _cover {
    final itemCover = widget.item?.cover;
    if (itemCover != null && itemCover.isNotEmpty) return itemCover;
    final trackCover = widget.track.cover;
    if (trackCover != null && trackCover.isNotEmpty) return trackCover;
    return null;
  }

  /// Whether this page's song is the one the player is on.
  bool get _isPlaying => _sameAs(widget.track, widget.player.track);

  static bool _sameAs(Track a, Track b) {
    if (a.id.isNotEmpty && b.id.isNotEmpty) return a.id == b.id;
    return a.name == b.name && a.artist == b.artist;
  }

  @override
  void initState() {
    super.initState();
    _skin = CoverSkinStore.cached(_cover, widget.track.name);
    unawaited(
      CoverSkinStore.load(_cover, widget.track.name).then((skin) {
        if (mounted) setState(() => _skin = skin);
      }),
    );
    _loadLyrics();
    widget.player.addListener(_onPlayer);
  }

  @override
  void dispose() {
    widget.player.removeListener(_onPlayer);
    super.dispose();
  }

  void _onPlayer() {
    if (mounted) setState(() {});
  }

  void _loadLyrics() {
    final id = widget.track.id;
    if (id.isEmpty) {
      setState(() => _note = '示例数据没有歌词');
      return;
    }
    widget.player.api.lyrics(id).then((lyrics) {
      if (!mounted) return;
      setState(() {
        _lyrics = lyrics;
        _note = lyrics.message ?? '暂无歌词';
      });
    }).catchError((Object _) {
      if (mounted) setState(() => _note = '歌词加载失败');
    });
  }

  void _playPause() {
    if (_isPlaying) {
      widget.player.toggle();
    } else {
      widget.player.play(widget.track, _cover, widget.item?.name);
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final inset = MediaQuery.paddingOf(context);
    final colors = _skin.colors;
    // The artwork's last stretch is already the page colour, so the hero is
    // kept tight: the title sits right under the fade, with no empty band
    // between the two.
    final heroHeight = size.height * 0.40;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: const Color(0x00000000),
        statusBarIconBrightness: _skin.topLight
            ? Brightness.dark
            : Brightness.light,
        statusBarBrightness: _skin.topLight ? Brightness.light : Brightness.dark,
        systemNavigationBarColor: const Color(0x00000000),
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: ColoredBox(
        color: colors.bg,
        child: Stack(
          children: <Widget>[
            Positioned.fill(
              child: Column(
                children: <Widget>[
                  SizedBox(
                    height: heroHeight,
                    width: double.infinity,
                    child: _Hero(skin: _skin, colors: colors),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 30),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          const SizedBox(height: 8),
                          _Meta(
                            track: widget.track,
                            colors: colors,
                            liked: _liked,
                            onLike: () => setState(() => _liked = !_liked),
                            translateAvailable:
                                _lyrics?.hasTranslations ?? false,
                            translated: _showTrans,
                            onTranslate: () =>
                                setState(() => _showTrans = !_showTrans),
                          ),
                          const SizedBox(height: 18),
                          _Scrubber(
                            player: widget.player,
                            colors: colors,
                            enabled: _isPlaying,
                          ),
                          const SizedBox(height: 6),
                          _Times(
                            player: widget.player,
                            track: widget.track,
                            colors: colors,
                            playing: _isPlaying,
                          ),
                          const SizedBox(height: 2),
                          // Why nothing sounds out loud has to be visible here,
                          // not hidden in the sheet: no copyright, a dead stream
                          // or a decoder the phone lacks.
                          _Notice(player: widget.player, colors: colors),
                          Expanded(
                            child: _LyricBand(
                              player: widget.player,
                              lyrics: _lyrics,
                              note: _note,
                              colors: colors,
                              playing: _isPlaying,
                              translated: _showTrans,
                              // Room for the app's capsule, which now stays
                              // pinned along the bottom on this page too.
                              bottomInset: 58 + inset.bottom,
                              onLine: (line) {
                                if (_isPlaying) {
                                  final total = widget.player.duration.value;
                                  if (total > 0) {
                                    widget.player.seek(line.atMs / total);
                                  }
                                } else {
                                  _playPause();
                                }
                              },
                            ),
                          ),
                          SizedBox(height: inset.bottom),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              // Clear of the glass rim: the bevel bends the hero art behind
              // this button, never the button itself.
              left: 24,
              top: inset.top + 4,
              child: _Disc(
                size: 40,
                color: _skin.topLight
                    ? colors.fog.withOpacity(0.34)
                    : const Color(0x2E000000),
                onTap: widget.onBack,
                child: GlyphBack(
                  size: 20,
                  color: _skin.topLight ? colors.ink : const Color(0xFFFFFFFF),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/* ------------------------------------------------------------------- hero -- */

class _Hero extends StatelessWidget {
  const _Hero({required this.skin, required this.colors});

  final CoverSkin skin;
  final CoverColors colors;

  @override
  Widget build(BuildContext context) {
    final provider = skin.provider;
    return ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          // The ground colour sits underneath, so the hero is never a hole
          // while the artwork is still coming down the wire.
          ColoredBox(color: colors.bg),
          if (provider != null) ...<Widget>[
            // The artwork itself stays sharp; only its lower half softens.
            Image(image: provider, fit: BoxFit.cover, gaplessPlayback: true),
            // A second, blurred pass is masked in from the middle down, so the
            // cover dissolves into the ground colour instead of ending on an
            // edge. Both passes resolve the same cached file.
            ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (rect) {
                return const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: <Color>[
                    Color(0x00000000),
                    Color(0x00000000),
                    Color(0xFF000000),
                    Color(0xFF000000),
                  ],
                  stops: <double>[0, 0.74, 0.90, 1],
                ).createShader(rect);
              },
              child: ImageFiltered(
                imageFilter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                child: Image(
                  image: provider,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                ),
              ),
            ),
          ],
          // The artwork is pulled a little toward the page's own light, so a
          // different cover never makes the screen feel like another app.
          ColoredBox(color: colors.bg.withOpacity(0.10)),
          // The lower half dissolves into the ground colour: no edge, no card.
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[
                  const Color(0x00000000),
                  const Color(0x00000000),
                  colors.bg.withOpacity(0.20),
                  colors.bg.withOpacity(0.55),
                  colors.bg.withOpacity(0.90),
                  colors.bg,
                ],
                stops: const <double>[0, 0.74, 0.82, 0.90, 0.96, 1],
              ),
            ),
          ),
          // The wash above already ends on the page colour, and it is the page
          // colour itself rather than the near-white fog: the strip under the
          // artwork must read as the page continuing, never as a gap.
        ],
      ),
    );
  }
}

/* ------------------------------------------------------------------- meta -- */

class _Meta extends StatelessWidget {
  const _Meta({
    required this.track,
    required this.colors,
    required this.liked,
    required this.onLike,
    required this.translateAvailable,
    required this.translated,
    required this.onTranslate,
  });

  final Track track;
  final CoverColors colors;
  final bool liked;
  final VoidCallback onLike;
  final bool translateAvailable;
  final bool translated;
  final VoidCallback onTranslate;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  track.name,
                  maxLines: 1,
                  softWrap: false,
                  style: tokText(
                    17,
                    weight: FontWeight.w600,
                    color: colors.ink,
                    letterSpacing: -0.2,
                    lineHeight: 20,
                  ),
                ),
              ),
              const SizedBox(height: 5),
              Text(
                track.artist,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tokText(11, color: colors.muted),
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        // The translation switch sits beside the star and wears the same disc,
        // so it reads as one more action on the song rather than a control bar.
        if (translateAvailable) ...<Widget>[
          _Disc(
            size: 30,
            color: colors.ink.withOpacity(translated ? 0.48 : 0.22),
            onTap: onTranslate,
            child: Text(
              '译',
              style: tokText(
                12,
                weight: FontWeight.w600,
                color: const Color(0xFFFFFFFF).withOpacity(
                  translated ? 1 : 0.72,
                ),
              ),
            ),
          ),
          const SizedBox(width: 7),
        ],
        _Disc(
          size: 30,
          color: colors.ink.withOpacity(0.48),
          onTap: onLike,
          child: CustomPaint(
            size: const Size(13.5, 13.5),
            painter: _StarPainter(
              color: const Color(0xFFFFFFFF).withOpacity(liked ? 1 : 0.86),
            ),
          ),
        ),
      ],
    );
  }
}

class _Disc extends StatelessWidget {
  const _Disc({
    required this.size,
    required this.color,
    required this.child,
    this.onTap,
  });

  final double size;
  final Color color;
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        alignment: Alignment.center,
        child: child,
      ),
    );
  }
}

class _StarPainter extends CustomPainter {
  const _StarPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final outer = w * 0.5;
    final inner = outer * 0.42;
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final r = i.isEven ? outer : inner;
      final angle = -math.pi / 2 + i * math.pi / 5;
      final x = w / 2 + r * math.cos(angle);
      final y = h / 2 + r * math.sin(angle);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _StarPainter old) => old.color != color;
}

/* --------------------------------------------------------------- progress -- */

class _Scrubber extends StatelessWidget {
  const _Scrubber({
    required this.player,
    required this.colors,
    required this.enabled,
  });

  final PlayerController player;
  final CoverColors colors;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 24,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = math.max(1.0, constraints.maxWidth);
          void seekTo(double x) {
            if (!enabled) return;
            player.seek((x / width).clamp(0.0, 1.0));
          }

          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) => seekTo(d.localPosition.dx),
            onHorizontalDragUpdate: (d) => seekTo(d.localPosition.dx),
            child: Center(
              child: ValueListenableBuilder<int>(
                valueListenable: player.position,
                builder: (context, _, __) {
                  return ValueListenableBuilder<int>(
                    valueListenable: player.duration,
                    builder: (context, duration, __) {
                      final frac = enabled && duration > 0
                          ? (player.position.value / duration).clamp(0.0, 1.0)
                          : 0.0;
                      return Stack(
                        children: <Widget>[
                          Container(
                            height: 3.5,
                            decoration: BoxDecoration(
                              color: colors.ink.withOpacity(0.16),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                          FractionallySizedBox(
                            widthFactor: frac,
                            child: Container(
                              height: 3.5,
                              decoration: BoxDecoration(
                                color: colors.ink,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  );
                },
              ),
            ),
          );
        },
      ),
    );
  }
}

class _Times extends StatelessWidget {
  const _Times({
    required this.player,
    required this.track,
    required this.colors,
    required this.playing,
  });

  final PlayerController player;
  final Track track;
  final CoverColors colors;
  final bool playing;

  static String _clock(int ms) {
    final sec = ms ~/ 1000;
    return '${sec ~/ 60}:${(sec % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 22,
      child: ValueListenableBuilder<int>(
        valueListenable: player.position,
        builder: (context, position, __) {
          return ValueListenableBuilder<int>(
            valueListenable: player.duration,
            builder: (context, duration, __) {
              final total = playing && duration > 0
                  ? duration
                  : secondsOf(track) * 1000;
              final now = playing ? position : 0;
              return Stack(
                children: <Widget>[
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      _clock(now),
                      style: tokText(10.5, color: colors.muted),
                    ),
                  ),
                  Align(
                    alignment: Alignment.center,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: player.cycleQuality,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(50),
                          border: Border.all(
                            color: colors.ink.withOpacity(0.20),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Text(
                              player.quality.label,
                              style: tokText(
                                9.8,
                                color: colors.ink.withOpacity(0.72),
                              ),
                            ),
                            const SizedBox(width: 3),
                            CustomPaint(
                              size: const Size(6, 4),
                              painter: _CaretPainter(
                                colors.ink.withOpacity(0.55),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      total > 0 ? _clock(total) : '--:--',
                      style: tokText(10.5, color: colors.muted),
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

/// One quiet line that says why the page is silent, when it is: no copyright,
/// a stream that refuses to load, a format the phone cannot decode.
class _Notice extends StatelessWidget {
  const _Notice({required this.player, required this.colors});

  final PlayerController player;
  final CoverColors colors;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: player,
      builder: (context, _) {
        final text = player.notice;
        if (text == null || text.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(top: 4),
          child: SizedBox(
            width: double.infinity,
            child: Text(
              text,
              style: tokText(10.5, color: colors.ink.withOpacity(0.60)),
            ),
          ),
        );
      },
    );
  }
}

class _CaretPainter extends CustomPainter {
  const _CaretPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final paint = Paint()
      ..color = color
      ..strokeWidth = w * 0.16
      ..style = PaintingStyle.stroke;
    final path = Path()
      ..moveTo(0, h)
      ..lineTo(w / 2, 0)
      ..lineTo(w, h);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _CaretPainter old) => old.color != color;
}

/* ----------------------------------------------------------------- lyrics -- */

class _LyricBand extends StatefulWidget {
  const _LyricBand({
    required this.player,
    required this.lyrics,
    required this.note,
    required this.colors,
    required this.playing,
    required this.translated,
    required this.bottomInset,
    required this.onLine,
  });

  final PlayerController player;
  final Lyrics? lyrics;
  final String note;
  final CoverColors colors;
  final bool playing;
  final bool translated;
  final double bottomInset;
  final ValueChanged<LyricLine> onLine;

  @override
  State<_LyricBand> createState() => _LyricBandState();
}

class _LyricBandState extends State<_LyricBand> {
  static const double _rowPlain = 46;
  static const double _rowTrans = 64;

  /// Rows grow when a translation sits under the original, so the scroll maths
  /// and the scroll-to-current animation stay on the same grid.
  double get _row => widget.translated ? _rowTrans : _rowPlain;

  final ScrollController _scroll = ScrollController();
  int _active = -1;

  @override
  void initState() {
    super.initState();
    _active = _indexAt();
    widget.player.position.addListener(_tick);
  }

  @override
  void didUpdateWidget(covariant _LyricBand old) {
    super.didUpdateWidget(old);
    if (old.player != widget.player) {
      old.player.position.removeListener(_tick);
      widget.player.position.addListener(_tick);
    }
  }

  @override
  void dispose() {
    widget.player.position.removeListener(_tick);
    _scroll.dispose();
    super.dispose();
  }

  int _indexAt() {
    final lyrics = widget.lyrics;
    if (lyrics == null || lyrics.lines.isEmpty) return -1;
    final at = widget.playing ? widget.player.position.value : 0;
    return lyrics.indexAt(at);
  }

  void _tick() {
    final active = _indexAt();
    if (active == _active) return;
    setState(() => _active = active);
    _scrollTo(active);
  }

  void _scrollTo(int active) {
    if (!_scroll.hasClients || active < 1) return;
    final view = _scroll.position.viewportDimension;
    final target = (active * _row - view * 0.30).clamp(
      0.0,
      _scroll.position.maxScrollExtent,
    );
    _scroll.animateTo(
      target,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final lyrics = widget.lyrics;
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        if (lyrics == null || lyrics.lines.isEmpty)
          Padding(
            padding: EdgeInsets.only(top: 24, bottom: widget.bottomInset),
            child: Align(
              alignment: Alignment.topLeft,
              child: Text(
                lyrics == null && widget.note == '正在载入歌词…'
                    ? '正在载入歌词…'
                    : widget.note,
                style: tokText(
                  14,
                  color: widget.colors.ink.withOpacity(0.55),
                ),
              ),
            ),
          )
        else
          ListView.builder(
            controller: _scroll,
            padding: EdgeInsets.only(top: 10, bottom: widget.bottomInset + 8),
            itemExtent: _row,
            itemCount: lyrics.lines.length,
            itemBuilder: (context, i) {
              final line = lyrics.lines[i];
              final active = i == _active;
              final next = i + 1 < lyrics.lines.length
                  ? lyrics.lines[i + 1].atMs
                  : line.atMs + 6000;
              final trans = widget.translated
                  ? lyrics.translationAt(line.atMs)
                  : null;
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => widget.onLine(line),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      if (active)
                        _SungLine(
                          player: widget.player,
                          line: line,
                          endMs: next,
                          colors: widget.colors,
                          playing: widget.playing,
                        )
                      else
                        Text(
                          line.text,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tokText(
                            14,
                            color: widget.colors.ink.withOpacity(
                              _fade(i - _active),
                            ),
                            lineHeight: 20,
                          ),
                        ),
                      if (trans != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            trans,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: tokText(
                              trans.length > 26 ? 10.5 : 11.5,
                              color: widget.colors.ink.withOpacity(
                                active ? 0.72 : _fade(i - _active) * 0.75,
                              ),
                              lineHeight: 16,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        // The strip fades at both ends, so a line never gets cut by the edge.
        Align(
          alignment: Alignment.topCenter,
          child: IgnorePointer(
            child: SizedBox(
              height: 18,
              width: double.infinity,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: <Color>[
                      widget.colors.bg,
                      widget.colors.bg.withOpacity(0),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: IgnorePointer(
            child: SizedBox(
              height: 22,
              width: double.infinity,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: <Color>[
                      widget.colors.bg.withOpacity(0),
                      widget.colors.bg,
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  static double _fade(int distance) {
    switch (distance) {
      case 1:
        return 0.52;
      case 2:
        return 0.30;
      case 3:
        return 0.15;
      default:
        return 0.08;
    }
  }
}

/// The line being sung: each character darkens as its own moment passes, at
/// frame rate rather than on the player's timer.
class _SungLine extends StatelessWidget {
  const _SungLine({
    required this.player,
    required this.line,
    required this.endMs,
    required this.colors,
    required this.playing,
  });

  final PlayerController player;
  final LyricLine line;
  final int endMs;
  final CoverColors colors;
  final bool playing;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: player.position,
      builder: (context, _, __) {
        final position = playing ? player.position.value : line.atMs;
        final span = math.max(1, endMs - line.atMs);
        final frac = ((position - line.atMs) / span).clamp(0.0, 1.0);
        final chars = line.text.split('');
        final lit = frac * chars.length;
        final spans = <InlineSpan>[];
        for (var i = 0; i < chars.length; i++) {
          final a = 0.28 + 0.72 * (lit - i).clamp(0.0, 1.0);
          spans.add(
            TextSpan(
              text: chars[i],
              style: TextStyle(color: colors.ink.withOpacity(a)),
            ),
          );
        }
        return Text.rich(
          TextSpan(children: spans),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: tokText(
            17.5,
            weight: FontWeight.w600,
            color: colors.ink,
            lineHeight: 21,
            letterSpacing: 0.2,
          ),
        );
      },
    );
  }
}