/// Level three: one song. Cover, title, artist, the play / favourite / download
/// pills, and — for cloud uploads — the real file name and ALAC details. There
/// are no hard-coded lyrics: the Compose build's placeholder lyrics are gone.
library;

import 'package:flutter/widgets.dart';

import '../../data/appearance.dart';
import '../../data/cache.dart';
import '../../data/models.dart';
import '../../theme/tokens.dart';
import '../../widgets/cover_art.dart';
import '../../widgets/nav_bar.dart';
import '../../widgets/pill.dart';
import '../../widgets/top_blur.dart';
import '../player/player_controller.dart';

class SongPage extends StatelessWidget {
  const SongPage({
    super.key,
    required this.track,
    required this.item,
    required this.player,
    required this.onBack,
    this.onMenu,
  });

  final Track track;
  final Item? item;
  final PlayerController player;
  final VoidCallback onBack;
  final VoidCallback? onMenu;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final headTop = top + 48;
    final cover = item?.cover ?? track.cover;
    final scrollKey = 'song-${track.id.isEmpty ? track.name : track.id}';

    return Stack(
      children: <Widget>[
        Positioned.fill(
          child: Stack(
            children: <Widget>[
              CoverWash(
                cover: cover,
                height: 300,
                tint: Tok.bg,
                strength: 0.22,
              ),
              SingleChildScrollView(
                controller: SessionCache.list(scrollKey),
                child: Column(
                  children: <Widget>[
                    SizedBox(height: headTop + 14),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(22),
                        boxShadow: const <BoxShadow>[
                          BoxShadow(
                            color: Color(0x33000000),
                            blurRadius: 18,
                            offset: Offset(0, 8),
                          ),
                        ],
                      ),
                      child: CoverArt(
                        url: cover,
                        seed: track.name,
                        size: 196,
                        radius: 22,
                        decodeWidth: 400,
                      ),
                    ),
                    const SizedBox(height: 24),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Text(
                        track.name,
                        textAlign: TextAlign.center,
                        style: tokText(24, weight: FontWeight.w700),
                      ),
                    ),
                    if (track.alias != null) ...<Widget>[
                      const SizedBox(height: 6),
                      Text(
                        '（${track.alias}）',
                        style: tokText(12, color: Tok.faint),
                      ),
                    ],
                    const SizedBox(height: 10),
                    Text(track.artist, style: tokText(13, color: Tok.muted)),
                    Padding(
                      padding: const EdgeInsets.only(top: 20),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          Pill(
                            text: '播放',
                            filled: true,
                            glyph: true,
                            height: 36,
                            onTap: () =>
                                player.play(track, item?.cover, item?.name),
                          ),
                          const SizedBox(width: 10),
                          const Pill(text: '收藏', filled: false, height: 36),
                          const SizedBox(width: 10),
                          const Pill(text: '下载', filled: false, height: 36),
                        ],
                      ),
                    ),
                    const SizedBox(height: 30),
                    if (track.cloud) ...<Widget>[
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 30),
                        child: Text(
                          track.path.isEmpty ? track.name : track.path,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tokText(13, color: Tok.muted),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        [
                          'ALAC',
                          track.size,
                        ].where((s) => s.isNotEmpty).join(' · '),
                        style: tokText(11.5, color: Tok.faint),
                      ),
                    ],
                    const SizedBox(height: 150),
                  ],
                ),
              ),
            ],
          ),
        ),
        Align(
          alignment: Alignment.topCenter,
          child: TopBlur(
            height: headTop + 30,
            dark: Tok.dark,
            haze: GlassSettings.topHaze,
            blur: GlassSettings.topBlur,
            opacity: GlassSettings.topHazeOpacity,
          ),
        ),
        Align(
          alignment: Alignment.topCenter,
          child: Padding(
            padding: EdgeInsets.only(top: top),
            child: NavBar(title: track.name, onBack: onBack),
          ),
        ),
      ],
    );
  }
}
