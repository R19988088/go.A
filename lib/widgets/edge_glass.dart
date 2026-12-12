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

  /// The blank ring the page keeps around itself, on all four sides. It is the
  /// air the bevel bends: the page's own edge never touches the screen's edge,
  /// so the glass has a margin to work in and the first row of covers starts
  /// inside it instead of under the rim. Six dp, because the pages already keep
  /// their own 16 dp of content padding and the two add up to 22 — comfortably
  /// past the band, so nothing a page draws is stretched by the refraction.
  static const double inset = 5;

  /// How far the refraction reaches in from the page edge. Wide enough to bend
  /// the album art itself, not just the page margin.
  static const double band = 18;

  /// No gutter either: a strip of air down the sides turned the page into a
  /// card floating on a mat, and the corner of that card met the screen corner
  /// at a step. One pane means the page's own edge is the screen's edge.
  static const double gutter = 0;

  /// The band is one width the whole way round. A thinner top edge read as
  /// three separate strips with a seam where the corner arcs met them, and the
  /// pane only looks like one piece of glass when the bevel never changes
  /// width — the corners are then the same band turning through 90°.
  static const double topBand = band;

  /// Square to the screen. A rounded page corner cut a notch of page colour out
  /// of each corner, and a notch is the same tell as a gutter: the eye reads the
  /// pane as a card with a bite taken out. With no radius the pane is the whole
  /// screen, the two bevels meet in a single mitered corner, and there is no
  /// white wedge anywhere along the edge.
  static const double radius = 52;

  /// Page corner radius, concentric with [radius] and never negative.
  static const double pageRadius = radius > inset ? radius - inset : 0;

  /// How deep the bevel samples, as a multiple of [band] scaled by
  /// `GlassSettings.edgePull`. The sample runs from here at the rim to the
  /// inner edge, so the band only ever magnifies the strip that contains the
  /// page's first 12 dp — the cover's own edge, the first letter of a row. That
  /// strip is stretched out towards the rim; the map never folds, so it reads
  /// as a bulge, not a mirror.
  static const double pull = 12;

  /// The rim light is back on, but only on the pane's own outline. At the inset
  /// ring it drew a frame inside the page and read as a second piece of glass;
  /// sitting on the page's edge itself it is the highlight where the bevel
  /// turns over, which is the one cue that says "glass" over dark artwork.
  static const double tint = 0.035;
  static const double rim = 0.3;
  static const double vibrancy = 1.12;

  /// Inner shadow at the page edge: what makes the slab read as thick even
  /// where the page under it is blank.
  static const double shadow = 0.26;

  /// A diagonal glint where the light from the top left catches the rim.
  static const double spec = 0.3;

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
    // The dial is a percentage of the depth the band samples: at 100% the
    // strip from 10 dp inside the rim to the rim itself fills the glass,
    // magnified about two and a half times, which is where the cover's edge
    // visibly bends out into the rim.
    final pull = EdgeGlass.band * 0.36 * (GlassSettings.edgePull / 100);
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
      tint: EdgeGlass.tint,
      rim: EdgeGlass.rim,
      vibrancy: EdgeGlass.vibrancy,
      // Anchored at the page, not at the screen. The morning version put the
      // band on the page's own rounded rect, and that is what made the edge read
      // as an arc: the bevel runs down the straight side, turns through the
      // 47 dp corner and comes back along the top as one continuous piece, with
      // the ring's 5 dp of air outside it. Anchoring it at the screen instead
      // squared the corners off and the edge stopped looking round.
      inset: EdgeGlass.inset,
      shadow: EdgeGlass.shadow,
      topBand: EdgeGlass.topBand,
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
    final gutter = EdgeGlass.gutter;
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

    // The page sits in the ring, square-cornered and with no drop shadow: a
    // shadow at this boundary drew a soft line around the page, and a rounded
    // corner left a wedge of page colour inside the screen's square corner —
    // both read as the pane being two pieces. With neither, the only thing the
    // eye finds at the edge is the bevel itself.
    final page = EdgeFrame(
      origin: Offset(inset + gutter, inset),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(EdgeGlass.pageRadius),
        child: widget.child,
      ),
    );

    final insetPage = inset + gutter == 0
        ? page
        : Padding(
            padding: EdgeInsets.fromLTRB(
              inset + gutter,
              inset,
              inset + gutter,
              inset,
            ),
            child: MediaQuery(
              data: media.copyWith(
                size: Size(
                  size.width - (inset + gutter) * 2,
                  size.height - inset * 2,
                ),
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
