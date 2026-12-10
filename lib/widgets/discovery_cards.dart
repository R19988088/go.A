/// The cards the recommendation page and the chart page share: a square
/// playlist card with its play count, a wide chart card with its top three
/// songs, and the heading that opens a block.
library;

import 'package:flutter/widgets.dart';

import '../data/models.dart';
import '../theme/tokens.dart';
import 'cover_art.dart';
import 'glyphs.dart';

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing});

  final String text;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: <Widget>[
        Expanded(
          child: Text(text, style: tokText(15, weight: FontWeight.w700)),
        ),
        if (trailing != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 1),
            child: Text(trailing!, style: tokText(11, color: Tok.faint)),
          ),
      ],
    );
  }
}

class PlaylistCard extends StatelessWidget {
  const PlaylistCard({super.key, required this.item, required this.onTap});

  final Item item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          AspectRatio(
            aspectRatio: 1,
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                CoverArt(
                  url: item.cover,
                  seed: item.id + item.name,
                  width: double.infinity,
                  height: double.infinity,
                  radius: 10,
                  decodeWidth: 360,
                ),
                if (item.plays != null)
                  Positioned(
                    top: 7,
                    right: 7,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3.5,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0x57000000),
                        borderRadius: BorderRadius.circular(50),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          const GlyphPlay(size: 8, color: Color(0xFFFFFFFF)),
                          const SizedBox(width: 3),
                          Text(
                            item.plays!,
                            style: tokText(
                              10,
                              color: const Color(0xFFFFFFFF),
                              weight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 7),
          Text(
            item.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: tokText(
              13,
              weight: FontWeight.w600,
              color: Tok.ink,
              lineHeight: 17,
            ),
          ),
          if (item.sub.isNotEmpty) ...<Widget>[
            const SizedBox(height: 3),
            Text(
              item.sub,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: tokText(11, color: Tok.faint),
            ),
          ],
        ],
      ),
    );
  }
}

class ChartCard extends StatelessWidget {
  const ChartCard({super.key, required this.item, required this.onTap});

  final Item item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Tok.chip,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: <Widget>[
            CoverArt(
              url: item.cover,
              seed: item.id + item.name,
              size: 74,
              radius: 9,
              decodeWidth: 200,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: <Widget>[
                      Flexible(
                        child: Text(
                          item.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tokText(14, weight: FontWeight.w700),
                        ),
                      ),
                      if (item.sub.isNotEmpty) ...<Widget>[
                        const SizedBox(width: 6),
                        Text(
                          item.sub,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tokText(10.5, color: Tok.faint),
                        ),
                      ],
                    ],
                  ),
                  if (item.preview.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 6),
                    for (var i = 0; i < item.preview.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 3),
                        child: Row(
                          children: <Widget>[
                            SizedBox(
                              width: 13,
                              child: Text(
                                '${i + 1}',
                                style: tokText(
                                  10.5,
                                  color: Tok.muted,
                                  weight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Expanded(
                              child: Text(
                                item.preview[i].name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: tokText(
                                  12,
                                  color: Tok.ink,
                                  weight: FontWeight.w500,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                item.preview[i].artist,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: tokText(11, color: Tok.muted),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
