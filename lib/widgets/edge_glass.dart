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

/// The ring, the bevel and the page corner, all derived from the screen.
///
/// The bevel sets the scale: it is a fraction of the shortest side, and the ring
/// and the corner are fractions of the bevel. Nothing here is a hand-picked dp,
/// because that is what let the corner drift out of proportion when the bevel
/// grew — a 47 dp corner next to a 18 dp bevel is a card, not a rim.
class EdgeMetrics {
  const EdgeMetrics({
    required this.inset,
    required this.band,
    required this.pageRadius,
  });

  /// Air between the screen and the page, on all four sides.
  final double inset;

  /// How deep the bevel samples, the same on every edge.
  final double band;

  /// The page's corner, which the bevel turns through.
  final double pageRadius;

  /// The page's edge plus the ring: where the glass starts.
  double get radius => pageRadius + inset;
}

class EdgeGlass extends StatefulWidget {
  const EdgeGlass({super.key, required this.child});

  final Widget child;

  /// The rim light sits on the page's own outline. Over dark artwork it is the
  /// highlight where the bevel turns over — the cue that says "glass" — and over
  /// a white page it simply disappears, so it never draws a frame.
  static const double tint = 0.035;
  static const double rim = 0.3;
  static const double vibrancy = 1.12;

  /// Inner shadow at the page edge: what makes the slab read as thick even
  /// where the page under it is blank.
  static const double shadow = 0.26;

  /// A diagonal glint where the light from the top left catches the rim.
  static const double spec = 0.3;

  /// Everything the pane measures, derived from the screen instead of dialled.
  ///
  /// One number decides the rest: the bevel is a fraction of the shortest side,
  /// and the ring, the corner and the pull are fractions of the bevel, so the
  /// whole edge keeps its proportions on a small phone, a big phone and a
  /// tablet. Sizing them by hand is what made the corner drift too large — the
  /// bevel grew with the screen and the corner did not.
  ///
  /// On a 411 dp wide phone: bevel 18.1, ring 4.5, corner 36.2.
  static EdgeMetrics metricsOf(BuildContext context) =>
      metricsForSize(MediaQuery.sizeOf(context));

  static EdgeMetrics metricsForSize(Size size) {
    final side = size.shortestSide <= 0 ? 400.0 : size.shortestSide;
    final band = (side * 0.044).clamp(12.0, 26.0);
    return EdgeMetrics(
      // The air outside the glass: a quarter of the bevel, so the ring is a
      // hairline of page colour at any size and never a mat.
      inset: band * 0.25,
      // One width the whole way round. A thinner top edge read as three strips
      // with a seam where the corner arcs met them; one width turns the corners
      // into the same band going round 90°.
      band: band,
      // The corner the bevel turns through: two bevel widths, which is where the
      // two straight sides meet without the inner edge pinching.
      pageRadius: band * 2,
    );
  }

  @override
  State<EdgeGlass> createState() => _EdgeGlassState();
}

class _EdgeGlassState extends State<EdgeGlass> {
  ui.ImageFilter? _filter;
  ui.Size? _builtSize;
  double _builtDpr = -1;
  double _builtPull = -1;
  double _builtBand = -1;

  @override
  void dispose() {
    _shader?.dispose();
    super.dispose();
  }

  ui.FragmentShader? _shader;

  void _ensure(EdgeMetrics metrics, ui.Size size, double dpr) {
    // The dial is a percentage of the depth the band samples: at 100% the strip
    // from two thirds of a bevel inside the rim to the rim itself fills the
    // glass, which is where the cover's edge visibly bends out into the rim.
    final pull = metrics.band * 0.36 * (GlassSettings.edgePull / 100);
    if (_filter != null &&
        _builtSize == size &&
        _builtDpr == dpr &&
        _builtPull == pull &&
        _builtBand == metrics.band) {
      return;
    }
    _shader?.dispose();
    final shader = GlassShaders.edgeShader(
      screen: size,
      dpr: dpr,
      band: metrics.band,
      radius: metrics.pageRadius,
      pull: pull,
      tint: EdgeGlass.tint,
      rim: EdgeGlass.rim,
      vibrancy: EdgeGlass.vibrancy,
      // Anchored at the page, not at the screen. The band sits on the page's own
      // rounded rect, and that is what makes the edge read as an arc: it runs
      // down the straight side, turns through the corner and comes back along
      // the top as one continuous piece, with the ring's air outside it.
      inset: metrics.inset,
      shadow: EdgeGlass.shadow,
      topBand: metrics.band,
      spec: EdgeGlass.spec,
    );
    _shader = shader;
    if (shader == null) {
      _filter = null;
    } else {
      // A shader filter alone still needs a real layer to read: handed straight
      // to [BackdropFilter] the engine paints it over an empty backdrop, and
      // because the band carries its own opacity, that showed up as a rim that
      // simply was not there. A hair of blur first (the lens composes its own
      // the same way) makes the pass sample the page again; at 0.01 dp it
      // changes no pixel, it only gives the shader an input.
      _filter = ui.ImageFilter.compose(
        outer: ui.ImageFilter.shader(shader),
        inner: ui.ImageFilter.blur(
          sigmaX: 0.01,
          sigmaY: 0.01,
          tileMode: ui.TileMode.clamp,
        ),
      );
    }
    _builtSize = size;
    _builtDpr = dpr;
    _builtPull = pull;
    _builtBand = metrics.band;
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
    final metrics = EdgeGlass.metricsForSize(size);
    final inset = metrics.inset;
    _ensure(metrics, size, media.devicePixelRatio);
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

    // The page sits in the ring, its corner round so the bevel can turn through
    // it as one continuous arc, and with no drop shadow: a shadow on this
    // boundary draws a soft line around the page, which is the tell that breaks
    // the pane into a card on a mat. The only thing the eye finds at the edge is
    // the bevel itself.
    final page = EdgeFrame(
      origin: Offset(inset, inset),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(metrics.pageRadius),
        child: widget.child,
      ),
    );

    final insetPage = Padding(
      padding: EdgeInsets.all(inset),
      child: MediaQuery(
        data: media.copyWith(
          size: Size(size.width - inset * 2, size.height - inset * 2),
          padding: pagePadding,
          viewPadding: pageViewPadding,
        ),
        child: page,
      ),
    );

    return ColoredBox(
      color: Tok.bg,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          insetPage,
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
