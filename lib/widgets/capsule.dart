/// The floating capsule. The optics are the AndroidLiquidGlass reference:
/// the reference's own rounded-rect SDF/gradient, an 8 dp real gaussian
/// diffusion composed before a 24 dp lens. The tint is the dark smoked plate
/// the app asks for in both themes, with white type, a 10% black rim, a one-
/// device-pixel 80% white core with a cool bloom and a fixed drop shadow that
/// stays out of the Appearance dials.
library;

import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../data/appearance.dart';
import '../features/player/player_controller.dart';
import '../theme/tokens.dart';
import 'cover_art.dart';
import 'glass.dart';
import 'glyphs.dart';

class Capsule extends StatefulWidget {
  const Capsule({
    super.key,
    required this.player,
    required this.onOpenSheet,
    required this.onOpenLyrics,
    required this.onOpenList,
    required this.onOpenSong,
  });

  final PlayerController player;
  final VoidCallback onOpenSheet;
  final VoidCallback onOpenLyrics;
  final VoidCallback onOpenList;
  final VoidCallback onOpenSong;

  @override
  State<Capsule> createState() => _CapsuleState();
}

class _CapsuleState extends State<Capsule> {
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
      '${GlassSettings.saturation}',
      '${GlassSettings.brightness}',
      '${GlassSettings.depth}',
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
      height: GlassSettings.height * 66,
      amount: GlassSettings.amount * 66,
      chroma: GlassSettings.chroma,
      saturation: GlassSettings.saturation,
      brightness: GlassSettings.brightness,
      depth: GlassSettings.depth ? 1 : 0,
      radius: GlassSettings.corner * 33,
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
    final bottom = MediaQuery.paddingOf(context).bottom;
    final screen = MediaQuery.sizeOf(context);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final radius = GlassSettings.corner * 33;
    // The filter input is padded by the blur, but its centre is still the
    // capsule centre; the shader uses this rect for the capsule's half size.
    final rect = ui.Rect.fromLTWH(
      12,
      screen.height - bottom - 14 - 66,
      screen.width - 24,
      66,
    );
    return Padding(
      padding: EdgeInsets.only(left: 12, right: 12, bottom: bottom + 14),
      child: SizedBox(
        height: 66,
        width: double.infinity,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            boxShadow: const <BoxShadow>[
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
            ],
          ),
          child: Stack(
            children: <Widget>[
              Positioned.fill(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(radius),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      _ensure(rect, dpr);
                      final filter = _filter;
                      // The smoked plate stays the app's own tint; its opacity
                      // is one of the Appearance dials.
                      final content = Stack(
                        fit: StackFit.expand,
                        children: <Widget>[
                          ColoredBox(
                            color: Color.fromARGB(
                              (255 * GlassSettings.opacity).round(),
                              Tok.dark ? 0x12 : 0x0F,
                              Tok.dark ? 0x12 : 0x0F,
                              Tok.dark ? 0x12 : 0x12,
                            ),
                          ),
                          _CapsuleContent(
                            player: widget.player,
                            onOpenSheet: widget.onOpenSheet,
                            onOpenLyrics: widget.onOpenLyrics,
                            onOpenList: widget.onOpenList,
                            onOpenSong: widget.onOpenSong,
                          ),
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
                    painter: _InnerGlowPainter(radius: radius, dpr: dpr),
                  ),
                ),
              ),
              // A fine 10% black rim above the glass, not a configurable dial.
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: _BarOutlinePainter(radius: radius),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CapsuleContent extends StatelessWidget {
  const _CapsuleContent({
    required this.player,
    required this.onOpenSheet,
    required this.onOpenLyrics,
    required this.onOpenList,
    required this.onOpenSong,
  });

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
          padding: const EdgeInsetsDirectional.only(start: 8, end: 7),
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
              // Equal 54/55 dp insets put the whole text block on the geometric
              // centre of the bar, not the centre of the gap left between the
              // cover and the play button.
              Positioned.fill(
                left: 54,
                right: 55,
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
                            style: tokText(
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
                                  style: tokText(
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
class _InnerGlowPainter extends CustomPainter {
  const _InnerGlowPainter({required this.radius, required this.dpr});

  final double radius;
  final double dpr;

  @override
  void paint(Canvas canvas, Size size) {
    final shape = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    canvas
      ..save()
      ..clipRRect(shape);

    void stroke(
      double widthInDevicePx,
      Color color, {
      double blurInDevicePx = 0,
    }) {
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = widthInDevicePx / dpr
        ..color = color
        ..blendMode = BlendMode.plus;
      if (blurInDevicePx > 0) {
        paint.maskFilter = MaskFilter.blur(
          BlurStyle.normal,
          blurInDevicePx / dpr,
        );
      }
      canvas.drawRRect(shape, paint);
    }

    // The colour is the effect: cool cyan fades to violet well inside the rim.
    stroke(42, const Color(0x0AB18CFF), blurInDevicePx: 16);
    stroke(20, const Color(0x127FD4FF), blurInDevicePx: 6);
    // Exactly one device pixel inside the clip, with no blur to thicken it.
    stroke(2, const Color(0xCCFFFFFF));

    canvas.restore();
  }

  @override
  bool shouldRepaint(_InnerGlowPainter oldDelegate) =>
      oldDelegate.radius != radius || oldDelegate.dpr != dpr;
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
