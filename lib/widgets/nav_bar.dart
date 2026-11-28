/// The 48 dp navigation bar shared by the collection and song pages: back,
/// title, then the two unbound icons the Compose build also showed. The title
/// is centered and the icons sit at the edges, matching the lyrics header.
library;

import 'package:flutter/widgets.dart';

import '../theme/tokens.dart';
import 'glyphs.dart';

class NavBar extends StatelessWidget {
  const NavBar({
    super.key,
    required this.title,
    required this.onBack,
    this.onMenu,
  });

  final String title;
  final VoidCallback onBack;
  final VoidCallback? onMenu;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48,
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(left: 52, right: 98),
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: tokText(17, weight: FontWeight.w600),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(left: 6, right: 8),
            child: Row(
              children: <Widget>[
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onBack,
                  child: SizedBox(
                    width: 44,
                    height: 44,
                    child: Center(child: GlyphBack(color: Tok.ink)),
                  ),
                ),
                const Spacer(),
                SizedBox(
                  width: 44,
                  height: 44,
                  child: Center(child: GlyphSearch(color: Tok.ink)),
                ),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onMenu,
                  child: SizedBox(
                    width: 44,
                    height: 44,
                    child: Center(child: GlyphMore(color: Tok.ink)),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
