/// The two pill buttons: a filled red one and the chip one, sized and spaced
/// exactly as the Compose `Pill`.
library;

import 'package:flutter/widgets.dart';

import '../theme/tokens.dart';
import 'glyphs.dart';

class Pill extends StatelessWidget {
  const Pill({
    super.key,
    required this.text,
    required this.filled,
    this.glyph = false,
    this.shuffle = false,
    this.height = 42,
    this.onTap,
  });

  final String text;
  final bool filled;
  final bool glyph;
  final bool shuffle;
  final double height;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        decoration: BoxDecoration(
          color: filled ? Tok.red : Tok.chip,
          borderRadius: BorderRadius.circular(50),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            if (glyph) ...<Widget>[
              const GlyphPlay(size: 11, color: Color(0xFFFFFFFF)),
              const SizedBox(width: 7),
            ],
            if (shuffle) ...<Widget>[
              GlyphShuffle(size: 13, color: Tok.muted),
              const SizedBox(width: 7),
            ],
            Text(
              text,
              style: tokText(
                13,
                weight: FontWeight.w600,
                color: filled ? const Color(0xFFFFFFFF) : Tok.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
