/// The bar every page above the library wears.
///
/// It is the home page's own menu button — the same [GlassLens] call, the same
/// 46 dp round face, the same bevel — opened out to the page's width and then
/// contracted back into that bead on the left. Nothing is drawn twice and
/// nothing is a copy of the page behind it: one surface, one lens.
///
/// The search and overflow icons the Compose build showed are gone: a page the
/// user has already opened is not where a search or the app menu starts.
library;

import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../data/appearance.dart';
import '../theme/tokens.dart';
import 'edge_glass.dart';
import 'glass_lens.dart';
import 'glyphs.dart';

class NavBar extends StatefulWidget {
  const NavBar({super.key, required this.title, required this.onBack});

  /// The library's bar starts 12 dp inside the page, so the two pages do not
  /// jump when one opens over the other.
  static const double inset = 12;

  /// Air between the bead and the title, so a long name never runs under it.
  static const double gap = 10;

  /// The round face. It is the home page's menu button — 46 dp across, its own
  /// height as the bevel — so the two buttons are one object, not two looks.
  static const double size = 46;

  /// Same line as the library's capsule.
  static const double top = 3;

  final String title;
  final VoidCallback onBack;

  @override
  State<NavBar> createState() => _NavBarState();
}

class _NavBarState extends State<NavBar> with SingleTickerProviderStateMixin {
  late final AnimationController _collapse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 460),
  );

  late final CurvedAnimation _surface = CurvedAnimation(
    parent: _collapse,
    curve: Curves.easeInOutCubic,
  );

  late final CurvedAnimation _glyph = CurvedAnimation(
    parent: _collapse,
    curve: const Interval(0.55, 1, curve: Curves.easeOut),
  );

  late final CurvedAnimation _title = CurvedAnimation(
    parent: _collapse,
    curve: const Interval(0.6, 1, curve: Curves.easeOut),
  );

  @override
  void initState() {
    super.initState();
    _collapse.forward();
  }

  @override
  void dispose() {
    _glyph.dispose();
    _title.dispose();
    _surface.dispose();
    _collapse.dispose();
    super.dispose();
  }

  /// Where this bar actually sits on the screen. The pages hang it under the
  /// status bar, and the lens needs screen coordinates, not local ones.
  Offset _origin() {
    final box = context.findRenderObject();
    if (box is RenderBox && box.hasSize) return box.localToGlobal(Offset.zero);
    return Offset(0, MediaQuery.paddingOf(context).top);
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    // `MediaQuery` reports the whole screen, but the page is inset from it by
    // the glass edge: the bar has to end where the page ends, or it hangs past
    // the right rim and reads as shifted right.
    final pageWidth =
        screen.width - (GlassSettings.edge ? EdgeGlass.inset * 2 : 0);
    // The lens samples in *screen* space: the shader is handed the centre of
    // its shape and pulls against it. This bar is laid out under the status bar
    // by its page, so a rectangle built from the bar's own top-left put the
    // shader's shape a status bar too high — the bead then wore only the outer
    // edge of a bevel that belonged to the empty space above it, which is why
    // its refraction sat in a thin band instead of around the face. The layout
    // stays local; only the rectangle the lens is told about is moved out to
    // the screen.
    final origin = _origin();
    final bar = ui.Rect.fromLTWH(
      NavBar.inset,
      NavBar.top,
      pageWidth - NavBar.inset * 2,
      NavBar.size,
    );
    final bead = ui.Rect.fromLTWH(
      NavBar.inset,
      NavBar.top,
      NavBar.size,
      NavBar.size,
    );

    return SizedBox(
      height: NavBar.size + NavBar.top * 2,
      child: AnimatedBuilder(
        animation: _collapse,
        builder: (context, _) {
          // Same height at both ends, so this is the menu button opened out: it
          // closes from the right and never moves its left edge or its line.
          final surface = ui.Rect.lerp(bar, bead, _surface.value)!;
          return Stack(
            clipBehavior: Clip.none,
            children: <Widget>[
              Positioned(
                left: surface.left,
                top: surface.top,
                width: surface.width,
                height: surface.height,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: widget.onBack,
                  // The home page's menu button, call for call: the same
                  // surface, the same radius, the same bevel constant, no
                  // shadow. Only the glyph differs. The one added argument is
                  // the spectral split, which the shader scales by the face's
                  // own area — a 377 dp bar reaches 0.01, a 46 dp bead reaches
                  // 0.3 at its diagonals, and seven taps spread that far across a
                  // bead's small pull read as grey wedges rather than a fringe.
                  child: GlassLens(
                    rect: surface.shift(origin),
                    radius: NavBar.size / 2,
                    bevel: GlassLens.beadBevel,
                    chroma: 0,
                    shadow: false,
                    child: Center(
                      child: Opacity(
                        opacity: _glyph.value,
                        child: GlyphBack(size: 20, color: Tok.ink),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned.fill(
                left: NavBar.inset + NavBar.size + NavBar.gap,
                // Equal to the left: the title sits on the page's centre line,
                // not on the centre of the gap the bead leaves behind, and it
                // still never runs under the bead.
                right: NavBar.inset + NavBar.size + NavBar.gap,
                child: IgnorePointer(
                  child: Center(
                    child: Opacity(
                      opacity: _title.value,
                      child: Text(
                        widget.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: tokText(17, weight: FontWeight.w600),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
