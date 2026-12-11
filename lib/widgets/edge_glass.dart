/// The whole screen as one pane of glass: a blank ring of the page colour, the
/// page inset and clipped to its own corner, and a band along the rim that
/// refracts the page live.
///
/// The band is a real backdrop filter, so the page under it is what gets bent —
/// the same pixels the frame is drawing, not a captured copy of them. The
/// shader is [edge_refraction.frag]; its pull is zero at the inner edge of the
/// bevel, which is why there is no seam where the band ends.
library;

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../data/appearance.dart';
import '../theme/tokens.dart';
import 'glass.dart';

/// Where the page's top-left corner sits in screen coordinates.
///
/// The lenses hand a screen-space rectangle to a backdrop shader, which they
/// used to get away with because the page was the screen. Once the page is laid
/// out inset, they have to add this or their whole optics land a few dp off —
/// which showed up as a capsule bending only a thin strip under itself.
class EdgeFrame extends InheritedWidget {
  const EdgeFrame({super.key, required this.origin, required super.child});

  final Offset origin;

  static Offset originOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<EdgeFrame>()?.origin ??
      Offset.zero;

  @override
  bool updateShouldNotify(EdgeFrame oldWidget) => oldWidget.origin != origin;
}

class EdgeGlass extends StatefulWidget {
  const EdgeGlass({super.key, required this.child});

  final Widget child;

  /// Blank page-colour ring between the screen edge and the page.
  static const double inset = 5;

  /// How far the refraction reaches in from the page edge: half the width the
  /// frame had, which keeps the bevel inside the page's own margin.
  static const double band = 7;

  /// Outer corner radius: the physical glass.
  static const double radius = 48;

  /// Page corner radius, concentric with [radius].
  static const double pageRadius = radius - inset;

  /// Inward pull at the page edge, as the maximum the band can carry without
  /// folding (half of [band]) scaled by `GlassSettings.edgePull`. Kept here as
  /// the reference number; the live value is the dial's.
  static const double pull = 3;

  /// Diffusion and spectral split at the page edge.
  static const double blur = 1.5;
  static const double chroma = 0.3;

  /// White film over the band, the one-pixel rim light, and vibrancy.
  static const double tint = 0.05;
  static const double rim = 0.6;
  static const double vibrancy = 1.05;

  /// Inner shadow at the page edge: what makes the slab read as thick even
  /// where the page under it is blank.
  static const double shadow = 0.08;

  @override
  State<EdgeGlass> createState() => _EdgeGlassState();
}

class _EdgeGlassState extends State<EdgeGlass> {
  ui.ImageFilter? _filter;
  ui.Size? _builtSize;
  double _builtDpr = -1;
  double _builtPull = -1;

  @override
  void dispose() {
    _shader?.dispose();
    super.dispose();
  }

  ui.FragmentShader? _shader;

  void _ensure(ui.Size size, double dpr) {
    // The dial is a percentage of the widest pull the band can carry without
    // folding: past half the band the rim starts sampling its own opposite
    // side, which is the copy the user can see.
    final pull = EdgeGlass.band * 0.5 * (GlassSettings.edgePull / 100);
    if (_filter != null &&
        _builtSize == size &&
        _builtDpr == dpr &&
        _builtPull == pull) {
      return;
    }
    _shader?.dispose();
    final shader = GlassShaders.edgeShader(
      screen: size,
      dpr: dpr,
      band: EdgeGlass.band,
      radius: EdgeGlass.pageRadius,
      pull: pull,
      chroma: EdgeGlass.chroma,
      blur: EdgeGlass.blur,
      tint: EdgeGlass.tint,
      rim: EdgeGlass.rim,
      vibrancy: EdgeGlass.vibrancy,
      inset: EdgeGlass.inset,
      shadow: EdgeGlass.shadow,
    );
    _shader = shader;
    _filter = shader == null ? null : ui.ImageFilter.shader(shader);
    _builtSize = size;
    _builtDpr = dpr;
    _builtPull = pull;
  }

  @override
  Widget build(BuildContext context) {
    // Switched off in the appearance sheet: hand the child straight through, so
    // the page is the screen again — full bleed, no ring, no backdrop pass.
    // The lenses read their origin from [EdgeFrame], which is absent here, and
    // that is exactly right: nothing is inset.
    if (!GlassSettings.edge) return widget.child;

    final media = MediaQuery.of(context);
    final size = media.size;
    final inset = EdgeGlass.inset;
    _ensure(size, media.devicePixelRatio);
    final filter = _filter;

    // The page is laid out [inset] dp in from every edge, so the pages' own
    // metrics have to lose that margin: the clock keeps its distance from the
    // screen top rather than from the page.
    final pagePadding = media.padding.copyWith(
      top: math.max(0, media.padding.top - inset),
    );
    final pageViewPadding = media.viewPadding.copyWith(
      top: math.max(0, media.viewPadding.top - inset),
    );

    return ColoredBox(
      color: Tok.bg,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.all(EdgeGlass.inset),
            child: MediaQuery(
              data: media.copyWith(
                size: Size(size.width - inset * 2, size.height - inset * 2),
                padding: pagePadding,
                viewPadding: pageViewPadding,
              ),
              // The lenses sample the screen in screen coordinates, so they need
              // to know where the page begins instead of assuming (0, 0).
              child: EdgeFrame(
                origin: Offset(inset, inset),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(EdgeGlass.pageRadius),
                    boxShadow: const <BoxShadow>[
                      BoxShadow(
                        color: Color(0x24000000),
                        blurRadius: 18,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(EdgeGlass.pageRadius),
                    child: widget.child,
                  ),
                ),
              ),
            ),
          ),
          if (filter != null)
            Positioned.fill(
              child: IgnorePointer(
                child: BackdropFilter(
                  filter: filter,
                  child: const SizedBox.expand(),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
