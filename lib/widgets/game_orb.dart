/// The game-mode button: the same liquid glass as the capsule, small enough to
/// sit beside it. It is its own lens rather than an icon on the bar, so the
/// page behind it refracts through the button.
library;

import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../data/appearance.dart';
import 'glass_lens.dart';
import 'glyphs.dart';

class GameOrb extends StatefulWidget {
  const GameOrb({super.key, required this.rect, required this.onTap});

  final ui.Rect rect;
  final VoidCallback onTap;

  @override
  State<GameOrb> createState() => _GameOrbState();
}

class _GameOrbState extends State<GameOrb> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final side = widget.rect.width;
    final radius = GlassSettings.corner * side / 2;
    return Transform.scale(
      scale: _down ? 0.92 : 1,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _down = true),
        onTapCancel: () => setState(() => _down = false),
        onTap: () {
          setState(() => _down = false);
          widget.onTap();
        },
        child: GlassLens(
          rect: widget.rect,
          radius: radius,
          bevel: side,
          glow: 0.8,
          shadow: false,
          child: Center(
            child: GlyphGamepad(
              size: side * 0.42,
              color: const Color(0xF2FFFFFF),
            ),
          ),
        ),
      ),
    );
  }
}
