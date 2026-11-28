/// The full player: the Compose sheet exactly — a dark page washed by the cover,
/// drag handle, 236 dp cover, title / artist, the source and quality chips, the
/// white scrubber with no thumb, shuffle / repeat flanking the transport, and
/// "下滑收起". The cover chip on the bar opens a timed LRC page; that page can
/// switch back to this artwork view with its "封面" chip.
library;

import 'package:flutter/widgets.dart';

import '../../data/format.dart';
import '../../data/lyrics.dart';
import '../../theme/tokens.dart';
import '../../widgets/cover_art.dart';
import '../../widgets/glyphs.dart';
import 'player_controller.dart';

class PlayerSheet extends StatelessWidget {
  const PlayerSheet({super.key, required this.player, required this.onClose});

  final PlayerController player;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final status = MediaQuery.paddingOf(context).top;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {},
      child: ColoredBox(
        color: Tok.sheet,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            CoverWash(
              cover: player.cover,
              height: 330,
              tint: Tok.sheet,
              strength: 0.30,
            ),
            ListenableBuilder(
              listenable: player,
              builder: (context, _) {
                final track = player.track;
                return Column(
                  children: <Widget>[
                    SizedBox(height: status),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: onClose,
                      child: SizedBox(
                        height: 26,
                        width: double.infinity,
                        child: Center(
                          child: Container(
                            width: 36,
                            height: 4,
                            decoration: BoxDecoration(
                              color: const Color(0x4DFFFFFF),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(26),
                        boxShadow: const <BoxShadow>[
                          BoxShadow(
                            color: Color(0x66000000),
                            blurRadius: 24,
                            offset: Offset(0, 12),
                          ),
                        ],
                      ),
                      child: CoverArt(
                        url: player.cover,
                        seed: track.name,
                        size: 236,
                        radius: 26,
                        decodeWidth: 400,
                      ),
                    ),
                    const SizedBox(height: 30),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Text(
                        track.name,
                        textAlign: TextAlign.center,
                        style: tokText(
                          22,
                          weight: FontWeight.w700,
                          color: const Color(0xFFFFFFFF),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      track.artist,
                      style: tokText(13, color: const Color(0x8CFFFFFF)),
                    ),
                    const SizedBox(height: 30),
                    if (track.cloud)
                      Column(
                        children: <Widget>[
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 30),
                            child: Text(
                              track.path.isEmpty ? track.name : track.path,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: tokText(
                                13,
                                color: const Color(0xB3FFFFFF),
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            [
                              'ALAC',
                              track.size,
                            ].where((s) => s.isNotEmpty).join(' · '),
                            style: tokText(
                              11.5,
                              color: const Color(0x66FFFFFF),
                            ),
                          ),
                        ],
                      ),
                    const SizedBox(height: 18),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: <Widget>[
                        Text(
                          player.source == null
                              ? '来自我的收藏'
                              : '来自歌单 · ${player.source}',
                          style: tokText(11.5, color: const Color(0x47FFFFFF)),
                        ),
                        const SizedBox(width: 10),
                        if (track.cloud)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0x1FFFFFFF),
                              borderRadius: BorderRadius.circular(50),
                            ),
                            child: Text(
                              'ALAC · 本机解码',
                              style: tokText(
                                11,
                                color: const Color(0xB3FFFFFF),
                              ),
                            ),
                          )
                        else
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: player.cycleQuality,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0x1FFFFFFF),
                                borderRadius: BorderRadius.circular(50),
                              ),
                              child: Text(
                                '音质 · ${player.quality.label}',
                                style: tokText(
                                  11,
                                  color: const Color(0xB3FFFFFF),
                                ),
                              ),
                            ),
                          ),
                        const SizedBox(width: 8),
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => player.showSheet(true, lyrics: true),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0x1FFFFFFF),
                              borderRadius: BorderRadius.circular(50),
                            ),
                            child: Text(
                              '歌词',
                              style: tokText(11, color: const Color(0xB3FFFFFF)),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (player.notice != null) ...<Widget>[
                      const SizedBox(height: 8),
                      Text(
                        player.notice!,
                        style: tokText(11.5, color: const Color(0xFFFFB4B4)),
                      ),
                    ],
                    const Spacer(),
                    ValueListenableBuilder<int>(
                      valueListenable: player.position,
                      builder: (context, position, _) {
                        return ValueListenableBuilder<int>(
                          valueListenable: player.duration,
                          builder: (context, duration, _) {
                            final progress = duration <= 0
                                ? 0.0
                                : (position / duration).clamp(0.0, 1.0);
                            return Column(
                              children: <Widget>[
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 24,
                                  ),
                                  child: _Scrubber(
                                    progress: progress,
                                    onSeek: player.seek,
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 24,
                                    vertical: 7,
                                  ),
                                  child: Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: <Widget>[
                                      Text(
                                        formatClock(player.elapsedSec),
                                        style: tokText(
                                          11,
                                          color: const Color(0x80FFFFFF),
                                        ),
                                      ),
                                      Text(
                                        duration <= 0
                                            ? '--:--'
                                            : formatClock(player.totalSec),
                                        style: tokText(
                                          11,
                                          color: const Color(0x80FFFFFF),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            );
                          },
                        );
                      },
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 26,
                        vertical: 8,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: <Widget>[
                          const GlyphShuffle(
                            size: 20,
                            color: Color(0xC7FFFFFF),
                          ),
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: player.rewind,
                            child: const SizedBox(
                              width: 44,
                              height: 44,
                              child: Center(
                                child: GlyphPrev(
                                  size: 24,
                                  color: Color(0xEBFFFFFF),
                                ),
                              ),
                            ),
                          ),
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: player.toggle,
                            child: Container(
                              width: 56,
                              height: 56,
                              decoration: const BoxDecoration(
                                color: Tok.red,
                                shape: BoxShape.circle,
                              ),
                              alignment: Alignment.center,
                              child: player.now
                                  ? const GlyphPause(size: 16)
                                  : const GlyphPlay(size: 17),
                            ),
                          ),
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => player.skip(1),
                            child: const SizedBox(
                              width: 44,
                              height: 44,
                              child: Center(
                                child: GlyphNext(
                                  size: 24,
                                  color: Color(0xEBFFFFFF),
                                ),
                              ),
                            ),
                          ),
                          const GlyphRepeat(size: 20, color: Color(0xC7FFFFFF)),
                        ],
                      ),
                    ),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: onClose,
                      child: Padding(
                        padding: EdgeInsets.only(top: 6, bottom: bottom + 10),
                        child: Text(
                          '下滑收起',
                          style: tokText(11, color: const Color(0x80FFFFFF)),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _Scrubber extends StatefulWidget {
  const _Scrubber({required this.progress, required this.onSeek});

  final double progress;
  final ValueChanged<double> onSeek;

  @override
  State<_Scrubber> createState() => _ScrubberState();
}

class LyricsSheet extends StatefulWidget {
  const LyricsSheet({super.key, required this.player, required this.onClose});

  final PlayerController player;
  final VoidCallback onClose;

  @override
  State<LyricsSheet> createState() => _LyricsSheetState();
}

class _LyricsSheetState extends State<LyricsSheet> {
  late String _trackId;
  late Future<Lyrics> _lyrics;

  @override
  void initState() {
    super.initState();
    _trackId = widget.player.track.id;
    _lyrics = _fetch();
    widget.player.addListener(_onPlayer);
  }

  @override
  void dispose() {
    widget.player.removeListener(_onPlayer);
    super.dispose();
  }

  void _onPlayer() {
    final id = widget.player.track.id;
    if (id == _trackId) return;
    _trackId = id;
    setState(() => _lyrics = _fetch());
  }

  Future<Lyrics> _fetch() async {
    final id = widget.player.track.id;
    if (id.isEmpty) return Lyrics.empty('示例数据没有歌词');
    try {
      return await widget.player.api.lyrics(id);
    } catch (_) {
      return Lyrics.empty('歌词加载失败');
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = MediaQuery.paddingOf(context).top;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {},
      child: ColoredBox(
        color: Tok.sheet,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            CoverWash(
              cover: widget.player.cover,
              height: 330,
              tint: Tok.sheet,
              strength: 0.30,
            ),
            ListenableBuilder(
              listenable: widget.player,
              builder: (context, _) {
                final track = widget.player.track;
                return Column(
                  children: <Widget>[
                    Expanded(
                      child: Stack(
                        fit: StackFit.expand,
                        children: <Widget>[
                          // Full-bleed: the lyrics start at the very top of
                          // the screen and run under the heading, exactly like
                          // the library pages run under their TopBlur.
                          FutureBuilder<Lyrics>(
                            future: _lyrics,
                            builder: (context, snapshot) {
                              final data = snapshot.data;
                              if (data == null) {
                                return Center(
                                  child: Text(
                                    '正在加载歌词…',
                                    style: tokText(
                                      13,
                                      color: const Color(0x66FFFFFF),
                                    ),
                                  ),
                                );
                              }
                              if (data.isEmpty) {
                                return Center(
                                  child: Text(
                                    data.message ?? '暂无歌词',
                                    style: tokText(
                                      14,
                                      color: const Color(0x66FFFFFF),
                                    ),
                                  ),
                                );
                              }
                              return _TimedLyrics(
                                player: widget.player,
                                lyrics: data,
                              );
                            },
                          ),
                          // The fade starts at y=0, behind the status bar,
                          // handle and title, so the lyrics dissolve all the
                          // way off the top instead of starting below a header.
                          Positioned(
                            top: 0,
                            left: 0,
                            right: 0,
                            height: status + 150,
                            child: IgnorePointer(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: <Color>[
                                      Tok.sheet,
                                      Tok.sheet,
                                      Tok.sheet.withAlpha(220),
                                      Tok.sheet.withAlpha(0),
                                    ],
                                    stops: const <double>[0, 0.35, 0.7, 1],
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            top: status,
                            left: 0,
                            right: 0,
                            height: 26,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: widget.onClose,
                              child: Center(
                                child: Container(
                                  width: 36,
                                  height: 4,
                                  decoration: BoxDecoration(
                                    color: const Color(0x4DFFFFFF),
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            top: status + 26,
                            left: 0,
                            right: 0,
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(24, 6, 24, 0),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: <Widget>[
                                  Text(
                                    track.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                    style: tokText(
                                      19,
                                      weight: FontWeight.w700,
                                      color: const Color(0xFFFFFFFF),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    track.artist,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                    style: tokText(
                                      12,
                                      color: const Color(0x8CFFFFFF),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    ValueListenableBuilder<int>(
                      valueListenable: widget.player.position,
                      builder: (context, position, _) {
                        return ValueListenableBuilder<int>(
                          valueListenable: widget.player.duration,
                          builder: (context, duration, _) {
                            final progress = duration <= 0
                                ? 0.0
                                : (position / duration).clamp(0.0, 1.0);
                            return Column(
                              children: <Widget>[
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 24,
                                  ),
                                  child: _Scrubber(
                                    progress: progress,
                                    onSeek: widget.player.seek,
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 24,
                                    vertical: 4,
                                  ),
                                  child: Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: <Widget>[
                                      Text(
                                        formatClock(widget.player.elapsedSec),
                                        style: tokText(
                                          11,
                                          color: const Color(0x80FFFFFF),
                                        ),
                                      ),
                                      Text(
                                        duration <= 0
                                            ? '--:--'
                                            : formatClock(
                                                widget.player.totalSec,
                                              ),
                                        style: tokText(
                                          11,
                                          color: const Color(0x80FFFFFF),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            );
                          },
                        );
                      },
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 48,
                        vertical: 8,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: <Widget>[
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: widget.player.rewind,
                            child: const SizedBox(
                              width: 44,
                              height: 44,
                              child: Center(
                                child: GlyphPrev(
                                  size: 23,
                                  color: Color(0xEBFFFFFF),
                                ),
                              ),
                            ),
                          ),
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: widget.player.toggle,
                            child: Container(
                              width: 54,
                              height: 54,
                              decoration: const BoxDecoration(
                                color: Tok.red,
                                shape: BoxShape.circle,
                              ),
                              alignment: Alignment.center,
                              child: widget.player.now
                                  ? const GlyphPause(size: 16)
                                  : const GlyphPlay(size: 17),
                            ),
                          ),
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => widget.player.skip(1),
                            child: const SizedBox(
                              width: 44,
                              height: 44,
                              child: Center(
                                child: GlyphNext(
                                  size: 23,
                                  color: Color(0xEBFFFFFF),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: widget.onClose,
                      child: Padding(
                        padding: EdgeInsets.only(top: 4, bottom: bottom + 10),
                        child: Text(
                          '下滑收起',
                          style: tokText(11, color: const Color(0x80FFFFFF)),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _TimedLyrics extends StatefulWidget {
  const _TimedLyrics({required this.player, required this.lyrics});

  final PlayerController player;
  final Lyrics lyrics;

  @override
  State<_TimedLyrics> createState() => _TimedLyricsState();
}

class _TimedLyricsState extends State<_TimedLyrics> {
  static const double _lineExtent = 64;
  final ScrollController _scroll = ScrollController();
  int _current = -1;

  @override
  void initState() {
    super.initState();
    _current = widget.lyrics.indexAt(widget.player.position.value);
    widget.player.position.addListener(_onTick);
    WidgetsBinding.instance.addPostFrameCallback((_) => _reveal(_current));
  }

  @override
  void didUpdateWidget(_TimedLyrics oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.lyrics != widget.lyrics) {
      _current = widget.lyrics.indexAt(widget.player.position.value);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _reveal(_current);
      });
    }
  }

  @override
  void dispose() {
    widget.player.position.removeListener(_onTick);
    _scroll.dispose();
    super.dispose();
  }

  void _onTick() {
    final next = widget.lyrics.indexAt(widget.player.position.value);
    if (next == _current) return;
    setState(() => _current = next);
    _reveal(next);
  }

  void _reveal(int index) {
    if (!_scroll.hasClients || index < 0) return;
    final viewport = _scroll.position.viewportDimension;
    final target = (index * _lineExtent - viewport / 2 + _lineExtent / 2)
        .clamp(0.0, _scroll.position.maxScrollExtent);
    _scroll.animateTo(
      target,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      controller: _scroll,
      itemExtent: _lineExtent,
      padding: const EdgeInsets.symmetric(vertical: 120, horizontal: 26),
      itemCount: widget.lyrics.lines.length,
      itemBuilder: (context, index) {
        final line = widget.lyrics.lines[index];
        final active = index == _current;
        return Center(
          child: AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            style: TextStyle(
              fontSize: active ? 16.5 : 14,
              height: 1.35,
              fontWeight: active ? FontWeight.w600 : FontWeight.w400,
              color: active
                  ? const Color(0xFFFFFFFF)
                  : const Color(0x66FFFFFF),
            ),
            child: Text(
              line.text,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        );
      },
    );
  }
}

class _ScrubberState extends State<_Scrubber> {
  double? _drag;
  double _width = 1;

  void _seekTo(double dx) {
    widget.onSeek((dx / _width).clamp(0.0, 1.0));
  }

  @override
  Widget build(BuildContext context) {
    final shown = _drag ?? widget.progress;
    return Semantics(
      key: const Key('player-progress'),
      label: 'progress',
      child: SizedBox(
        height: 30,
        width: double.infinity,
        child: LayoutBuilder(
          builder: (context, constraints) {
            _width = constraints.maxWidth <= 0 ? 1 : constraints.maxWidth;
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (details) => _seekTo(details.localPosition.dx),
              onHorizontalDragStart: (details) {
                setState(
                  () => _drag = (details.localPosition.dx / _width).clamp(
                    0.0,
                    1.0,
                  ),
                );
              },
              onHorizontalDragUpdate: (details) {
                setState(
                  () => _drag = (details.localPosition.dx / _width).clamp(
                    0.0,
                    1.0,
                  ),
                );
              },
              onHorizontalDragEnd: (_) {
                final value = _drag ?? widget.progress;
                setState(() => _drag = null);
                widget.onSeek(value);
              },
              onHorizontalDragCancel: () => setState(() => _drag = null),
              child: CustomPaint(
                size: Size(constraints.maxWidth, 30),
                painter: _ScrubberPainter(shown),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _ScrubberPainter extends CustomPainter {
  const _ScrubberPainter(this.progress);

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final centerY = size.height / 2;
    const trackHeight = 3.0;
    final track = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, centerY - trackHeight / 2, size.width, trackHeight),
      const Radius.circular(2),
    );
    canvas.drawRRect(track, Paint()..color = const Color(0x2EFFFFFF));
    final filled = size.width * progress.clamp(0.0, 1.0);
    if (filled > 0) {
      canvas.save();
      canvas.clipRRect(track);
      canvas.drawRect(
        Rect.fromLTWH(0, centerY - trackHeight / 2, filled, trackHeight),
        Paint()..color = const Color(0xFFFFFFFF),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ScrubberPainter old) => old.progress != progress;
}
