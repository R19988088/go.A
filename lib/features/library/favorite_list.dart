/// 收藏: the account header, the cloud-drive entry card (merged into 收藏,
/// never a fifth tab), the local-audio picker and the liked tracks.
library;

import 'package:flutter/widgets.dart';

import '../../data/cache.dart';
import '../../data/models.dart';
import '../../data/session.dart';
import '../../theme/tokens.dart';
import '../../widgets/cover_art.dart';
import '../../widgets/glyphs.dart';
import '../player/player_controller.dart';

class FavoriteList extends StatelessWidget {
  const FavoriteList({
    super.key,
    required this.player,
    required this.headTop,
    required this.favorites,
    required this.account,
    required this.onSignIn,
    required this.onSignOut,
    required this.onPickFile,
    required this.cloud,
    required this.onCloud,
  });

  final PlayerController player;
  final double headTop;
  final List<Track> favorites;
  final Account? account;
  final VoidCallback onSignIn;
  final VoidCallback onSignOut;
  final VoidCallback onPickFile;
  final List<Track> cloud;
  final VoidCallback onCloud;

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      controller: SessionCache.list('favorites'),
      padding: EdgeInsets.fromLTRB(16, headTop, 16, 132),
      itemCount: 1 + favorites.length,
      itemBuilder: (context, index) {
        if (index == 0) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              _AccountRow(
                account: account,
                onSignIn: onSignIn,
                onSignOut: onSignOut,
              ),
              if (cloud.isNotEmpty) ...<Widget>[
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onCloud,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: Tok.chip,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: <Widget>[
                        CoverArt(
                          url:
                              cloud
                                  .where((t) => t.cover != null)
                                  .firstOrNull
                                  ?.cover ??
                              '',
                          seed: '云盘',
                          size: 40,
                          radius: 9,
                          decodeWidth: 120,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                '云盘',
                                style: tokText(15, weight: FontWeight.w600),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                '${cloud.length} 首 · 上传的原始文件',
                                style: tokText(11.5, color: Tok.faint),
                              ),
                            ],
                          ),
                        ),
                        Text('›', style: tokText(20, color: Tok.faint)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
              ],
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  '共 ${favorites.length} 首 · 按最近收藏',
                  style: tokText(11.5, color: Tok.faint),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: <Widget>[
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: onPickFile,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: Tok.chip,
                          borderRadius: BorderRadius.circular(50),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            GlyphPlay(size: 11, color: Tok.muted),
                            const SizedBox(width: 6),
                            Text(
                              '打开本地音频',
                              style: tokText(11.5, color: Tok.muted),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'm4a / alac / flac / ogg / wav',
                      style: tokText(11, color: Tok.faint),
                    ),
                  ],
                ),
              ),
            ],
          );
        }
        final i = index - 1;
        final t = favorites[i];
        final playing = t.name == player.track.name;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => player.playQueue(favorites, i, null, '我的收藏'),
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
                        t.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tokText(
                          15,
                          weight: FontWeight.w600,
                          color: playing ? Tok.red : Tok.ink,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(t.artist, style: tokText(11.5, color: Tok.faint)),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(t.dur, style: tokText(11.5, color: Tok.faint)),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _AccountRow extends StatelessWidget {
  const _AccountRow({
    required this.account,
    required this.onSignIn,
    required this.onSignOut,
  });

  final Account? account;
  final VoidCallback onSignIn;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    final who = account;
    if (who != null) {
      return Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 14),
        child: Row(
          children: <Widget>[
            if (who.avatar.isNotEmpty)
              CoverArt(
                url: who.avatar,
                seed: who.nickname,
                size: 48,
                circle: true,
                decodeWidth: 160,
              )
            else
              Container(
                width: 48,
                height: 48,
                decoration: const BoxDecoration(
                  color: Tok.red,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text(
                  who.initial,
                  style: tokText(
                    20,
                    weight: FontWeight.w700,
                    color: const Color(0xFFFFFFFF),
                  ),
                ),
              ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    who.nickname,
                    style: tokText(16, weight: FontWeight.w700),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '网易云音乐 · UID ${who.userId}',
                    style: tokText(11.5, color: Tok.faint),
                  ),
                ],
              ),
            ),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onSignOut,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: Tok.chip,
                  borderRadius: BorderRadius.circular(50),
                ),
                child: Text('退出登录', style: tokText(11.5, color: Tok.muted)),
              ),
            ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 14),
      child: Row(
        children: <Widget>[
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(color: Tok.chip, shape: BoxShape.circle),
            alignment: Alignment.center,
            child: GlyphPlay(size: 16, color: Tok.faint),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('未登录', style: tokText(16, weight: FontWeight.w700)),
                const SizedBox(height: 3),
                Text('登录后同步你的收藏', style: tokText(11.5, color: Tok.faint)),
              ],
            ),
          ),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onSignIn,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              decoration: BoxDecoration(
                color: Tok.red,
                borderRadius: BorderRadius.circular(50),
              ),
              child: Text(
                '登录',
                style: tokText(
                  11.5,
                  weight: FontWeight.w600,
                  color: const Color(0xFFFFFFFF),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
