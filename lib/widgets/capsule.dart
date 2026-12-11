/// The floating capsule. The optics are the AndroidLiquidGlass reference and
/// live in [GlassLens]: this file is only what the bar says and does. The caller
/// owns the geometry because game mode puts a button beside the bar, so the
/// capsule no longer assumes the full screen width.
library;

import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../data/appearance.dart';
import '../features/player/player_controller.dart';
import '../theme/tokens.dart';
import 'cover_art.dart';
import 'glass_lens.dart';
import 'glyphs.dart';

class Capsule extends StatelessWidget {
  const Capsule({
    super.key,
    required this.rect,
    required this.player,
    required this.onOpenSheet,
    required this.onOpenLyrics,
    required this.onOpenList,
    required this.onOpenSong,
  });

  /// Where the bar sits in screen coordinates; the lens samples the screen in
  /// that space.
  final ui.Rect rect;

  final PlayerController player;
  final VoidCallback onOpenSheet;
  final VoidCallback onOpenLyrics;
  final VoidCallback onOpenList;
  final VoidCallback onOpenSong;

  @override
  Widget build(BuildContext context) {
    // A true capsule is half its height; a smaller corner dial is allowed.
    final radius = GlassSettings.corner * (rect.height / 2);
    return GlassLens(
      rect: rect,
      radius: radius,
      child: _CapsuleContent(
        height: rect.height,
        player: player,
        onOpenSheet: onOpenSheet,
        onOpenLyrics: onOpenLyrics,
        onOpenList: onOpenList,
        onOpenSong: onOpenSong,
      ),
    );
  }
}

class _CapsuleContent extends StatelessWidget {
  const _CapsuleContent({
    required this.height,
    required this.player,
    required this.onOpenSheet,
    required this.onOpenLyrics,
    required this.onOpenList,
    required this.onOpenSong,
  });

  /// The face's height, so the end inset can be the same distance the round
  /// play button already has above and below it.
  final double height;

  final PlayerController player;
  final VoidCallback onOpenSheet;
  final VoidCallback onOpenLyrics;
  final VoidCallback onOpenList;
  final VoidCallback onOpenSong;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: player,
      builder: (context, _) {
        final total = player.queue.length;
        final number = player.index >= 0 && total > 0
            ? '${player.index + 1} / $total'
            : '';
        return Padding(
          // Right inset = the air the 42 dp play button already has above and
          // below it, so the circle sits the same distance from the rim on all
          // three sides instead of hugging the end.
          padding: EdgeInsetsDirectional.only(start: 8, end: (height - 42) / 2),
          child: Stack(
            alignment: Alignment.center,
            children: <Widget>[
              Align(
                alignment: Alignment.centerLeft,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onOpenSong,
                  onLongPress: onOpenSheet,
                  child: SizedBox(
                    width: 46,
                    height: 46,
                    child: Center(
                      child: CoverArt(
                        url: player.cover,
                        seed: player.track.name,
                        size: 38,
                        circle: true,
                        decodeWidth: 120,
                      ),
                    ),
                  ),
                ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: player.toggle,
                  child: Container(
                    width: 42,
                    height: 42,
                    decoration: const BoxDecoration(
                      color: Tok.red,
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: player.now
                        ? const GlyphPause(size: 14)
                        : const GlyphPlay(size: 14),
                  ),
                ),
              ),
              // The two insets end up 62 dp from the bar's rim on both sides:
              // 8 + 54 at the cover, and 12 + 50 at the play button. Equal totals
              // put the whole text block on the geometric centre of the bar, not
              // the centre of the gap left between the cover and the button.
              Positioned.fill(
                left: 54,
                right: 50,
                child: Center(
                  // The whole title block is a single tap target: it goes
                  // straight to what is playing as a list (level three). A
                  // long-press still reaches the full player for lyrics/seek.
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onOpenList,
                    onLongPress: onOpenSheet,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 4,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: <Widget>[
                          Text(
                            player.track.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style:
                                tokText(
                                  13.5,
                                  weight: FontWeight.w600,
                                  color: const Color(0xFFFFFFFF),
                                ).copyWith(
                                  shadows: const <Shadow>[
                                    Shadow(
                                      color: Color(0x99000000),
                                      blurRadius: 8,
                                      offset: Offset(0, 2),
                                    ),
                                  ],
                                ),
                          ),
                          const SizedBox(height: 1),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: <Widget>[
                              Flexible(
                                child: Text(
                                  player.track.artist,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style:
                                      tokText(
                                        10.5,
                                        color: const Color(0xCCFFFFFF),
                                      ).copyWith(
                                        shadows: const <Shadow>[
                                          Shadow(
                                            color: Color(0x80000000),
                                            blurRadius: 6,
                                            offset: Offset(0, 1),
                                          ),
                                        ],
                                      ),
                                ),
                              ),
                              if (number.isNotEmpty) ...<Widget>[
                                const SizedBox(width: 8),
                                Text(
                                  number,
                                  maxLines: 1,
                                  style:
                                      tokText(
                                        10.5,
                                        weight: FontWeight.w500,
                                        color: const Color(0xC4FFFFFF),
                                      ).copyWith(
                                        fontFeatures: <ui.FontFeature>[
                                          ui.FontFeature.tabularFigures(),
                                        ],
                                        shadows: const <Shadow>[
                                          Shadow(
                                            color: Color(0x80000000),
                                            blurRadius: 6,
                                            offset: Offset(0, 1),
                                          ),
                                        ],
                                      ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
