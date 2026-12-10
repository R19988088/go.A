/// 私人 FM: one song at a time, fetched from the personal radio as the last
/// one ends. The page starts the radio on request, then keeps the queue it has
/// heard so prev walks back through it; the capsule's next button asks for the
/// next song too, through the player's queue-end hook.
library;

import 'package:flutter/widgets.dart';

import '../../data/api.dart';
import '../../data/cache.dart';
import '../../data/models.dart';
import '../../data/session.dart';
import '../../theme/tokens.dart';
import '../../widgets/cover_art.dart';
import '../../widgets/glyphs.dart';
import '../../widgets/pill.dart';
import '../../widgets/track_row.dart';
import '../player/player_controller.dart';

class FmPage extends StatefulWidget {
  const FmPage({
    super.key,
    required this.api,
    required this.player,
    required this.account,
    required this.headTop,
  });

  final Api api;
  final PlayerController player;
  final Account? account;
  final double headTop;

  @override
  State<FmPage> createState() => _FmPageState();
}

class _FmPageState extends State<FmPage> {
  bool _loading = false;
  String? _error;

  static const String _source = '私人 FM';

  bool get _onFm => widget.player.source == _source;

  @override
  void initState() {
    super.initState();
    widget.player.addListener(_onPlayer);
    widget.player.onQueueEnd = _next;
  }

  @override
  void dispose() {
    widget.player.removeListener(_onPlayer);
    if (widget.player.onQueueEnd == _next) widget.player.onQueueEnd = null;
    super.dispose();
  }

  void _onPlayer() {
    if (mounted) setState(() {});
  }

  Future<void> _next() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    Track? track;
    try {
      track = await widget.api.personalFm();
    } catch (_) {
      track = null;
    }
    if (!mounted) return;
    setState(() => _loading = false);
    if (track == null) {
      setState(() => _error = '没能取到下一首，检查一下网络再试');
      return;
    }
    final player = widget.player;
    if (_onFm) {
      player.appendAndPlay(track);
    } else {
      player.playQueue(<Track>[track], 0, track.cover, _source);
    }
  }

  @override
  Widget build(BuildContext context) {
    final player = widget.player;
    final queue = _onFm ? player.queue : const <Track>[];
    return ListView(
      controller: SessionCache.list(
        'fm-${widget.account?.userId.toString() ?? 'guest'}',
      ),
      padding: EdgeInsets.fromLTRB(16, widget.headTop, 16, 132),
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: <Widget>[
            Expanded(
              child: Text(
                '私人 FM',
                style: tokText(
                  22,
                  weight: FontWeight.w700,
                  color: Tok.ink,
                  letterSpacing: -0.3,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: Text('无尽推荐', style: tokText(11.5, color: Tok.faint)),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          widget.account == null
              ? '登录后，推荐会更懂你的口味'
              : '${widget.account!.nickname}，根据你的口味一首接一首',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: tokText(12, color: Tok.muted),
        ),
        const SizedBox(height: 26),
        if (!_onFm)
          _Intro(loading: _loading, error: _error, onStart: _next)
        else ...<Widget>[
          _Current(player: player, loading: _loading, onNext: _next),
          if (_error != null) ...<Widget>[
            const SizedBox(height: 12),
            Text(_error!, style: tokText(11.5, color: Tok.red)),
          ],
          if (queue.isNotEmpty) ...<Widget>[
            const SizedBox(height: 28),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                Expanded(
                  child: Text(
                    '播放列表',
                    style: tokText(15, weight: FontWeight.w700),
                  ),
                ),
                Text('${queue.length} 首', style: tokText(11, color: Tok.faint)),
              ],
            ),
            const SizedBox(height: 6),
            for (var i = 0; i < queue.length; i++)
              TrackRow(
                index: i + 1,
                track: queue[i],
                playing: i == player.index,
                onTap: () =>
                    player.playQueue(queue, i, queue[i].cover, _source),
              ),
          ],
        ],
      ],
    );
  }
}

class _Intro extends StatelessWidget {
  const _Intro({
    required this.loading,
    required this.error,
    required this.onStart,
  });

  final bool loading;
  final String? error;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        Container(
          width: 208,
          height: 208,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: <Color>[Color(0xFFD84457), Color(0xFF7C1D2A)],
            ),
            boxShadow: const <BoxShadow>[
              BoxShadow(
                color: Color(0x33C73043),
                blurRadius: 34,
                offset: Offset(0, 16),
              ),
            ],
          ),
          alignment: Alignment.center,
          child: const GlyphRadio(size: 64, color: Color(0xFFFFFFFF)),
        ),
        const SizedBox(height: 22),
        Text('私人 FM', style: tokText(24, weight: FontWeight.w800)),
        const SizedBox(height: 6),
        Text(
          '根据你的口味，一首接一首，不停推荐',
          textAlign: TextAlign.center,
          style: tokText(12, color: Tok.muted),
        ),
        const SizedBox(height: 22),
        Pill(
          text: loading ? '正在选歌…' : '开始播放',
          filled: true,
          glyph: !loading,
          onTap: loading ? null : onStart,
        ),
        if (error != null) ...<Widget>[
          const SizedBox(height: 12),
          Text(error!, style: tokText(11.5, color: Tok.red)),
        ],
      ],
    );
  }
}

class _Current extends StatelessWidget {
  const _Current({
    required this.player,
    required this.loading,
    required this.onNext,
  });

  final PlayerController player;
  final bool loading;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final track = player.track;
    return Column(
      children: <Widget>[
        CoverArt(
          url: player.cover,
          seed: track.name,
          size: 196,
          radius: 22,
          decodeWidth: 500,
        ),
        const SizedBox(height: 20),
        Text(
          track.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: tokText(20, weight: FontWeight.w700),
        ),
        const SizedBox(height: 5),
        Text(
          track.artist,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: tokText(12.5, color: Tok.muted),
        ),
        const SizedBox(height: 22),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Pill(
              text: player.now ? '暂停' : '继续',
              filled: false,
              onTap: player.toggle,
            ),
            const SizedBox(width: 10),
            Pill(
              text: loading ? '正在选歌…' : '下一首',
              filled: true,
              glyph: !loading,
              onTap: loading ? null : onNext,
            ),
          ],
        ),
      ],
    );
  }
}
