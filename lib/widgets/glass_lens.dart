/// One reusable liquid-glass surface: the reference's rounded-rect lens, the
/// real gaussian diffusion composed before it, the smoked plate, the
/// one-device-pixel white core and the 10% rim. The capsule and the gamepad
/// button are the same object at two sizes, so the optics live here once and
/// both read their dials from [GlassSettings].
library;

import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../data/appearance.dart';
import '../theme/tokens.dart';
import 'glass.dart';

class GlassLens extends StatefulWidget {
  const GlassLens({
    super.key,
    required this.rect,
    required this.radius,
    required this.child,
    this.bevel = 66,
    this.tint,
    this.glow = 1,
    this.shadow = true,
    this.chroma,
  });

  /// The surface in screen coordinates, logical pixels. The shader samples in
  /// screen space, so the caller must pass the real rectangle, not a local one.
  final ui.Rect rect;

  final double radius;
  final Widget child;

  /// Height the bevel and the pull are tuned against: the capsule's 66 dp, or
  /// a smaller height for a round button so the rim is not wider than the face.
  final double bevel;

  /// The bevel a 46 dp round face wears, and the only number either round
  /// button reads — the home menu button and the page's back button both take
  /// it from here, so the two can never drift apart. The reference's own lens
  /// is `lens(24, 24)`: a bevel of half the diameter. Handing a 46 dp face a
  /// bevel of its whole diameter puts both the band and the pull out of all
  /// proportion — the rim reads the far side of the face and the bead shows a
  /// straight seam across its middle wherever an edge passes behind it.
  static const double beadBevel = 24;

  final Color? tint;
  final double glow;
  final bool shadow;

  /// The spectral split, when a face is too small for the dial. The reference
  /// scales it by the face's own area — `p.x * p.y / (half.x * half.y)` — so a
  /// 46 dp bead reaches the full 0.3 at its diagonals while the 377 dp bar
  /// reaches 0.01. Seven taps spread across that much of a small pull stop
  /// being a fringe and become wedges, which is why a bead reads `0` here.
  final double? chroma;

  @override
  State<GlassLens> createState() => _GlassLensState();
}

class _GlassLensState extends State<GlassLens> {
  ui.FragmentShader? _shader;
  ui.ImageFilter? _filter;
  ui.Rect? _builtRect;
  double _builtDpr = -1;
  String _builtKey = '';

  @override
  void dispose() {
    _shader?.dispose();
    super.dispose();
  }

  void _ensure(ui.Rect rect, double dpr) {
    final key = <String>[
      '${GlassSettings.revision}',
      '${GlassSettings.corner}',
      '${GlassSettings.blur}',
      '${GlassSettings.height}',
      '${GlassSettings.amount}',
      '${GlassSettings.chroma}',
      '${widget.chroma}',
      '${GlassSettings.saturation}',
      '${GlassSettings.brightness}',
      '${GlassSettings.depth}',
      '${widget.radius}',
      '${widget.bevel}',
    ].join('|');
    if (_filter != null &&
        _builtRect == rect &&
        _builtDpr == dpr &&
        _builtKey == key) {
      return;
    }
    _shader?.dispose();
    final shader = GlassShaders.refractionShader(
      rect: rect,
      dpr: dpr,
      height: GlassSettings.height * widget.bevel,
      amount: GlassSettings.amount * widget.bevel,
      chroma: widget.chroma ?? GlassSettings.chroma,
      saturation: GlassSettings.saturation,
      brightness: GlassSettings.brightness,
      depth: GlassSettings.depth ? 1 : 0,
      radius: widget.radius,
    );
    _shader = shader;
    if (shader == null) {
      _filter = null;
    } else {
      final lens = ui.ImageFilter.shader(shader);
      final sigma = GlassSettings.blur;
      _filter = sigma <= 0
          ? lens
          // Reference order: vibrancy, blur(8dp), then lens. `compose` applies
          // `inner` first, so the lens sees the true gaussian blur. `sigma` is
          // in logical px; the engine scales it by the device pixel ratio.
          : ui.ImageFilter.compose(
              outer: lens,
              inner: ui.ImageFilter.blur(
                sigmaX: sigma,
                sigmaY: sigma,
                tileMode: ui.TileMode.clamp,
              ),
            );
    }
    _builtRect = rect;
    _builtDpr = dpr;
    _builtKey = key;
  }

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final radius = widget.radius;
    final tint =
        widget.tint ??
        Color.fromARGB(
          (255 * GlassSettings.opacity).round(),
          Tok.dark ? 0x12 : 0x0F,
          Tok.dark ? 0x12 : 0x0F,
          Tok.dark ? 0x12 : 0x12,
        );
    final content = Stack(
      fit: StackFit.expand,
      children: <Widget>[
        ColoredBox(color: tint),
        widget.child,
        if (GlassSettings.highlight > 0)
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: _EdgeHighlightPainter(
                  radius: radius,
                  alpha: 0.36 * GlassSettings.highlight,
                ),
              ),
            ),
          ),
      ],
    );
    return SizedBox(
      width: widget.rect.width,
      height: widget.rect.height,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          boxShadow: widget.shadow
              ? const <BoxShadow>[
                  BoxShadow(
                    color: Color(0x52000000),
                    blurRadius: 14,
                    offset: Offset(0, 4),
                  ),
                  BoxShadow(
                    color: Color(0x38000000),
                    blurRadius: 40,
                    offset: Offset(0, 12),
                    spreadRadius: 3,
                  ),
                ]
              : null,
        ),
        child: Stack(
          children: <Widget>[
            Positioned.fill(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(radius),
                child: Builder(
                  builder: (context) {
                    _ensure(widget.rect, dpr);
                    final filter = _filter;
                    if (filter == null) return content;
                    return BackdropFilter(filter: filter, child: content);
                  },
                ),
              ),
            ),
            // A one-device-pixel white core with a cool, feathered bloom: the
            // glow is layered light, not a solid white border.
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _InnerGlowPainter(
                    radius: radius,
                    dpr: dpr,
                    glow: widget.glow,
                    rim: GlassSettings.rim,
                  ),
                ),
              ),
            ),
            // A fine 10% black rim above the glass, not a configurable dial.
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(painter: _BarOutlinePainter(radius: radius)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BarOutlinePainter extends CustomPainter {
  const _BarOutlinePainter({required this.radius});

  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..color = const Color(0x1A000000);
    final rim = RRect.fromRectAndRadius(
      (Offset.zero & size).deflate(0.5),
      Radius.circular(radius > 0.5 ? radius - 0.5 : 0),
    );
    canvas.drawRRect(rim, paint);
  }

  @override
  bool shouldRepaint(_BarOutlinePainter oldDelegate) =>
      oldDelegate.radius != radius;
}

/// Light, not a second border. One physical pixel of 80% white sits on the
/// edge, while two wide, low-opacity cyan/violet layers bloom inward with
/// `plus`, so the edge reads as emitted light rather than white paint.
///
/// Both the white core and the bloom are authored against the 66 dp player bar
/// and scale with the face, so the 46 dp capsule wears the same contour instead
/// of a halo that fills it. [rim] is the dial: 0 removes the contour, 1 is the
/// reference.
class _InnerGlowPainter extends CustomPainter {
  const _InnerGlowPainter({
    required this.radius,
    required this.dpr,
    this.glow = 1,
    this.rim = 1,
  });

  final double radius;
  final double dpr;
  final double glow;
  final double rim;

  @override
  void paint(Canvas canvas, Size size) {
    final shape = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    final scale = (size.height / 66).clamp(0.35, 1.0);
    final light = glow * rim * scale;
    if (rim <= 0) return;

    canvas
      ..save()
      ..clipRRect(shape);

    void stroke(double widthInDevicePx, Color color, {double blur = 0}) {
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = widthInDevicePx / dpr
        ..color = color
        ..blendMode = BlendMode.plus;
      if (blur > 0) {
        paint.maskFilter = MaskFilter.blur(BlurStyle.normal, blur / dpr);
      }
      canvas.drawRRect(shape, paint);
    }

    // The colour is the effect: cool cyan fades to violet well inside the rim.
    stroke(42 * light, const Color(0x0AB18CFF), blur: 16 * scale);
    stroke(20 * light, const Color(0x127FD4FF), blur: 6 * scale);
    // Exactly one device pixel inside the clip, with no blur to thicken it.
    stroke(2, Color.fromARGB((0xCC * rim).round(), 255, 255, 255));

    canvas.restore();
  }

  @override
  bool shouldRepaint(_InnerGlowPainter oldDelegate) =>
      oldDelegate.radius != radius ||
      oldDelegate.dpr != dpr ||
      oldDelegate.glow != glow ||
      oldDelegate.rim != rim;
}

/// The reference highlight is a white stroke around the rounded rect, blurred
/// slightly and blended with `Plus`, not an additive wash over the whole face.
class _EdgeHighlightPainter extends CustomPainter {
  const _EdgeHighlightPainter({required this.radius, required this.alpha});

  final double radius;
  final double alpha;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..color = Color.fromARGB((255 * alpha).round(), 255, 255, 255)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.25)
      ..blendMode = BlendMode.plus;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)),
      paint,
    );
  }

  @override
  bool shouldRepaint(_EdgeHighlightPainter oldDelegate) =>
      oldDelegate.radius != radius || oldDelegate.alpha != alpha;
}
