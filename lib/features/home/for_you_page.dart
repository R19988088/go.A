/// The 为你推荐 page: the day's songs, the picks for the listener, the charts
/// and the playlists everyone gets — the same four blocks the desktop home
/// page has, in the phone's own card sizes. Everything comes from
/// [Discovery], fetched once and shared with the chart page.
library;

import 'package:flutter/widgets.dart';

import '../../data/api.dart';
import '../../data/cache.dart';
import '../../data/discovery.dart';
import '../../data/models.dart';
import '../../data/session.dart';
import '../../data/shelf.dart';
import '../../theme/tokens.dart';
import '../../widgets/cover_art.dart';
import '../../widgets/discovery_cards.dart';
import '../../widgets/glyphs.dart';
import '../player/player_controller.dart';

class ForYouPage extends StatefulWidget {
  const ForYouPage({
    super.key,
    required this.api,
    required this.shelf,
    required this.player,
    required this.account,
    required this.headTop,
    required this.onOpen,
    required this.onOpenSheet,
  });

  final Api api;
  final Shelf shelf;
  final PlayerController player;
  final Account? account;
  final double headTop;
  final ValueChanged<Item> onOpen;
  final VoidCallback onOpenSheet;

  @override
  State<ForYouPage> createState() => _ForYouPageState();
}

class _ForYouPageState extends State<ForYouPage> {
  Discovery? _data;
  bool _loading = true;
  String? _error;

  String get _key => widget.account?.userId.toString() ?? 'guest';

  @override
  void initState() {
    super.initState();
    final cached = Discovery.cached(_key);
    if (cached != null) {
      _data = cached;
      _loading = false;
    } else {
      _load();
    }
  }

  Future<void> _load({bool force = false}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await Discovery.load(
        widget.api,
        _key,
        signedIn: widget.account != null,
        force: force,
      );
      if (!mounted) return;
      setState(() {
        _data = data;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '检查一下网络再试';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final playlists = widget.shelf.playlists.take(4).toList();
    final favorites = widget.shelf.favorites.take(6).toList();
    return ListView(
      controller: SessionCache.list('for-you-$_key'),
      padding: EdgeInsets.fromLTRB(16, widget.headTop, 16, 132),
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: <Widget>[
            Expanded(
              child: Text(
                '为你推荐',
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
              child: Text(
                widget.account == null ? '离线推荐' : '根据你的收藏',
                style: tokText(11.5, color: Tok.faint),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          widget.account == null
              ? '从资料库和每日推荐里挑的'
              : '${widget.account!.nickname}，今天的歌曲和歌单都在这',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: tokText(12, color: Tok.muted),
        ),
        const SizedBox(height: 18),
        _NowPlaying(player: widget.player, onTap: widget.onOpenSheet),

        if (data == null) ...<Widget>[
          const SizedBox(height: 28),
          _State(
            loading: _loading,
            error: _error,
            onRetry: () => _load(force: true),
          ),
        ] else ...<Widget>[
          if (data.daily.isNotEmpty) ...<Widget>[
            const SizedBox(height: 22),
            _DailyCard(
              daily: data.daily,
              onTap: () => widget.onOpen(_dailyItem(data.daily)),
            ),
          ],
          if (data.recommended.isNotEmpty) ...<Widget>[
            const SizedBox(height: 26),
            SectionTitle('今日为你推荐', trailing: '${data.recommended.length} 个'),
            const SizedBox(height: 12),
            _Grid(
              items: data.recommended.take(6).toList(),
              onOpen: widget.onOpen,
            ),
          ],
          if (data.charts.isNotEmpty) ...<Widget>[
            const SizedBox(height: 26),
            const SectionTitle('官方榜单', trailing: '每日更新'),
            const SizedBox(height: 12),
            for (final chart in data.charts.take(4)) ...<Widget>[
              ChartCard(item: chart, onTap: () => widget.onOpen(chart)),
              const SizedBox(height: 10),
            ],
          ],
          if (data.featured.isNotEmpty) ...<Widget>[
            const SizedBox(height: 22),
            const SectionTitle('推荐歌单', trailing: '根据你的口味'),
            const SizedBox(height: 12),
            _Grid(items: data.featured, onOpen: widget.onOpen),
          ],
        ],

        if (playlists.isNotEmpty) ...<Widget>[
          const SizedBox(height: 26),
          const SectionTitle('你的歌单'),
          const SizedBox(height: 12),
          _Grid(items: playlists, onOpen: widget.onOpen),
        ],

        if (favorites.isNotEmpty) ...<Widget>[
          const SizedBox(height: 26),
          const SectionTitle('最近收藏'),
          const SizedBox(height: 4),
          for (final track in favorites)
            _FavoriteRow(
              track: track,
              playing: track.name == widget.player.track.name,
              onTap: () => widget.player.playQueue(
                widget.shelf.favorites,
                widget.shelf.favorites.indexOf(track),
                null,
                '我的收藏',
              ),
            ),
        ],
      ],
    );
  }

  Item _dailyItem(List<Track> daily) {
    final now = DateTime.now();
    return Item(
      id: 'daily-${now.year}-${now.month}-${now.day}',
      kind: Kind.playlist,
      name: '每日推荐',
      sub: '${daily.length} 首 · 每天为你挑选',
      cover: daily.first.cover ?? '',
      tracks: daily,
      kindLabel: '每日推荐',
    );
  }
}

class _Grid extends StatelessWidget {
  const _Grid({required this.items, required this.onOpen});

  final List<Item> items;
  final ValueChanged<Item> onOpen;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        for (var i = 0; i < items.length; i += 2) ...<Widget>[
          if (i > 0) const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: PlaylistCard(
                  item: items[i],
                  onTap: () => onOpen(items[i]),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: i + 1 < items.length
                    ? PlaylistCard(
                        item: items[i + 1],
                        onTap: () => onOpen(items[i + 1]),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// The day's songs as one wide card: the first cover behind a dark wash, the
/// date on it, and the way into the list.
class _DailyCard extends StatelessWidget {
  const _DailyCard({required this.daily, required this.onTap});

  final List<Track> daily;
  final VoidCallback onTap;

  static const List<String> _weekdays = <String>[
    '星期一',
    '星期二',
    '星期三',
    '星期四',
    '星期五',
    '星期六',
    '星期日',
  ];

  @override
  Widget build(BuildContext context) {
    final first = daily.first;
    final now = DateTime.now();
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: SizedBox(
          height: 136,
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              CoverArt(
                url: first.cover,
                seed: first.id + first.name,
                width: double.infinity,
                height: double.infinity,
                radius: 0,
                decodeWidth: 600,
              ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: <Color>[Color(0x33000000), Color(0xB3000000)],
                  ),
                ),
              ),
              Positioned(
                right: 14,
                top: -12,
                child: Text(
                  '${now.day}',
                  style: tokText(
                    72,
                    weight: FontWeight.w800,
                    color: const Color(0x1FFFFFFF),
                    letterSpacing: -3,
                  ),
                ),
              ),
              Positioned(
                left: 16,
                right: 16,
                bottom: 14,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text(
                            '${now.month}月${now.day}日 ${_weekdays[now.weekday - 1]} · ${daily.length} 首',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: tokText(
                              11.5,
                              weight: FontWeight.w600,
                              color: const Color(0xCCFFFFFF),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '每日推荐',
                            style: tokText(
                              22,
                              weight: FontWeight.w800,
                              color: const Color(0xFFFFFFFF),
                              letterSpacing: -0.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Container(
                      width: 42,
                      height: 42,
                      decoration: const BoxDecoration(
                        color: Color(0x33FFFFFF),
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: const GlyphPlay(size: 14),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _State extends StatelessWidget {
  const _State({
    required this.loading,
    required this.error,
    required this.onRetry,
  });

  final bool loading;
  final String? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    if (loading && error == null) {
      return Text('正在为你挑选…', style: tokText(12, color: Tok.faint));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          '推荐加载失败',
          style: tokText(14, weight: FontWeight.w600, color: Tok.ink),
        ),
        const SizedBox(height: 6),
        Text(error ?? '', style: tokText(11.5, color: Tok.faint)),
        const SizedBox(height: 10),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onRetry,
          child: Container(
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 18),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Tok.red,
              borderRadius: BorderRadius.circular(50),
            ),
            child: Text(
              '重试',
              style: tokText(
                12.5,
                weight: FontWeight.w600,
                color: const Color(0xFFFFFFFF),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _NowPlaying extends StatelessWidget {
  const _NowPlaying({required this.player, required this.onTap});

  final PlayerController player;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Tok.chip,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: <Widget>[
            CoverArt(
              url: player.cover,
              seed: player.track.name,
              size: 54,
              radius: 12,
              decodeWidth: 150,
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text('继续聆听', style: tokText(10.5, color: Tok.faint)),
                  const SizedBox(height: 3),
                  Text(
                    player.track.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tokText(15, weight: FontWeight.w600, color: Tok.ink),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    player.track.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tokText(11.5, color: Tok.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              width: 40,
              height: 40,
              decoration: const BoxDecoration(
                color: Tok.red,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: player.now
                  ? const GlyphPause(size: 13)
                  : const GlyphPlay(size: 13),
            ),
          ],
        ),
      ),
    );
  }
}

class _FavoriteRow extends StatelessWidget {
  const _FavoriteRow({
    required this.track,
    required this.playing,
    required this.onTap,
  });

  final Track track;
  final bool playing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    track.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tokText(
                      14.5,
                      weight: FontWeight.w600,
                      color: playing ? Tok.red : Tok.ink,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    track.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tokText(11, color: Tok.faint),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(track.dur, style: tokText(11, color: Tok.faint)),
            ),
          ],
        ),
      ),
    );
  }
}
