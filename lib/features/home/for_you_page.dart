/// The "为你推荐" home mode: what is playing, a few playlists, and the freshest
/// favourites. It is built from the library already on disk, so it never waits
/// on a second network round-trip just to fill the first screen.
library;

import 'package:flutter/widgets.dart';

import '../../data/cache.dart';
import '../../data/models.dart';
import '../../data/session.dart';
import '../../data/shelf.dart';
import '../../theme/tokens.dart';
import '../../widgets/cover_art.dart';
import '../../widgets/glyphs.dart';
import '../player/player_controller.dart';

class ForYouPage extends StatelessWidget {
  const ForYouPage({
    super.key,
    required this.shelf,
    required this.player,
    required this.account,
    required this.headTop,
    required this.onOpen,
    required this.onOpenSheet,
  });

  final Shelf shelf;
  final PlayerController player;
  final Account? account;
  final double headTop;
  final ValueChanged<Item> onOpen;
  final VoidCallback onOpenSheet;

  @override
  Widget build(BuildContext context) {
    final playlists = shelf.playlists.take(4).toList();
    final favorites = shelf.favorites.take(6).toList();
    return ListView(
      controller: SessionCache.list('for-you'),
      padding: EdgeInsets.fromLTRB(16, headTop, 16, 132),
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
                account == null ? '离线推荐' : '根据你的收藏',
                style: tokText(11.5, color: Tok.faint),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          account == null
              ? '从资料库里挑了一些最近没听的'
              : '${account!.nickname}，从你的收藏和歌单里挑的',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: tokText(12, color: Tok.muted),
        ),
        const SizedBox(height: 18),
        _NowPlaying(player: player, onTap: onOpenSheet),
        if (playlists.isNotEmpty) ...<Widget>[
          const SizedBox(height: 24),
          _Section('你的歌单'),
          const SizedBox(height: 12),
          for (var i = 0; i < playlists.length; i += 2) ...<Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(
                  child: _Card(item: playlists[i], onOpen: onOpen),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: i + 1 < playlists.length
                      ? _Card(item: playlists[i + 1], onOpen: onOpen)
                      : const SizedBox.shrink(),
                ),
              ],
            ),
            if (i + 2 < playlists.length) const SizedBox(height: 16),
          ],
        ],
        if (favorites.isNotEmpty) ...<Widget>[
          const SizedBox(height: 24),
          _Section('最近收藏'),
          const SizedBox(height: 4),
          for (var i = 0; i < favorites.length; i++)
            _FavoriteRow(
              track: favorites[i],
              playing: favorites[i].name == player.track.name,
              onTap: () => player.playQueue(
                shelf.favorites,
                shelf.favorites.indexOf(favorites[i]),
                null,
                '我的收藏',
              ),
            ),
        ],
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: tokText(15, weight: FontWeight.w700, color: Tok.ink),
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

class _Card extends StatelessWidget {
  const _Card({required this.item, required this.onOpen});

  final Item item;
  final ValueChanged<Item> onOpen;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => onOpen(item),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          AspectRatio(
            aspectRatio: 1,
            child: CoverArt(
              url: item.cover,
              seed: item.id + item.name,
              width: double.infinity,
              height: double.infinity,
              radius: 10,
              decodeWidth: 360,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            item.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: tokText(13, weight: FontWeight.w600, color: Tok.ink),
          ),
          const SizedBox(height: 3),
          Text(
            item.sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: tokText(11, color: Tok.faint),
          ),
        ],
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
