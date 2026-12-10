/// The dark top edge: the page behind it is frosted at one even strength — the
/// strip reads as a single pane of glass, not as something that thins out
/// downwards — and a black scrim seats the clock on it. The filter samples the
/// same frame's layer tree through `BackdropFilter`, so it follows every scroll
/// frame. Both the frost and the scrim dissolve over the block's foot, which is
/// what keeps the pane from ending on a rectangle's edge.
library;

import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import 'glass.dart';

class TopBlur extends StatefulWidget {
  const TopBlur({
    super.key,
    required this.height,
    this.dark = false,
    this.haze = true,
    this.blur = true,
    this.opacity = 1,
  });

  /// Kept so the pages that pass it can stay identical; the scrim is black in
  /// both themes now, so it no longer changes anything.
  final bool dark;

  /// The block's height, measured from the screen's top to just under the
  /// capsule, where both the frost and the scrim have dissolved.
  final double height;

  /// The black scrim itself. It is black in both themes: it is there to seat
  /// white text on the top edge, not to follow the page's colour.
  final bool haze;

  /// How strong that scrim is, 0…1. 0 leaves the clock straight on the cover.
  final double opacity;

  /// The frosted pane. With it off the top reads the covers untouched, and only
  /// the glass of the capsule itself blurs them.
  final bool blur;

  @override
  State<TopBlur> createState() => _TopBlurState();
}

class _TopBlurState extends State<TopBlur> {
  final List<ui.FragmentShader> _shaders = <ui.FragmentShader>[];
  ui.ImageFilter? _filter;
  double _builtHeight = -1;
  double _builtDpr = -1;

  @override
  void dispose() {
    for (final shader in _shaders) {
      shader.dispose();
    }
    super.dispose();
  }

  void _ensure(double dpr) {
    final height = widget.height + _overflow;
    if (_filter != null && _builtHeight == height && _builtDpr == dpr) {
      return;
    }
    for (final shader in _shaders) {
      shader.dispose();
    }
    _shaders.clear();
    final horizontal = GlassShaders.blurShader(
      dpr: dpr,
      height: height,
      horizontal: true,
    );
    final vertical = GlassShaders.blurShader(
      dpr: dpr,
      height: height,
      horizontal: false,
    );
    if (horizontal == null || vertical == null) {
      _filter = null;
    } else {
      _shaders.add(horizontal);
      _shaders.add(vertical);
      _filter = ui.ImageFilter.compose(
        inner: ui.ImageFilter.shader(horizontal),
        outer: ui.ImageFilter.shader(vertical),
      );
    }
    _builtHeight = height;
    _builtDpr = dpr;
  }

  /// The pane starts exactly at the window's top edge: that row is the blur's
  /// peak, and the gaussian is clamped there like any edge of a frosted pane.
  static const double _overflow = 0;

  /// The scrim's alpha at the very top, before the dial.
  static const double _peak = 0.72;

  @override
  Widget build(BuildContext context) {
    if (!widget.blur && !widget.haze) return const SizedBox.shrink();
    final dpr = MediaQuery.devicePixelRatioOf(context);
    if (widget.blur) _ensure(dpr);
    final filter = widget.blur ? _filter : null;
    final k = widget.opacity.clamp(0.0, 1.0);

    return IgnorePointer(
      child: SizedBox(
        height: widget.height,
        width: double.infinity,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            if (filter != null)
              Positioned(
                left: 0,
                right: 0,
                top: -_overflow,
                height: widget.height + _overflow,
                child: ClipRect(
                  child: BackdropFilter(
                    filter: filter,
                    child: const ColoredBox(color: Color(0x00000000)),
                  ),
                ),
              ),
            if (widget.haze && _peak * k > 0)
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    // A shade that really does fall from the top: strongest in
                    // the status row so the clock always has a bed, easing out
                    // and reaching nothing where the frost does.
                    colors: <Color>[
                      _black(_peak * k),
                      _black(_peak * k * 0.74),
                      _black(_peak * k * 0.34),
                      _black(0),
                    ],
                    stops: const <double>[0, 0.42, 0.76, 1],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  static Color _black(double alpha) =>
      Color(0xFF000000).withValues(alpha: alpha.clamp(0.0, 1.0));
}
