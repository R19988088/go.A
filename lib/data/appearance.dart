/// The liquid-glass dials exposed by the reference project's GlassPlayground,
/// plus the container/highlight/shadow values that the library also treats as
/// part of the material. Defaults mirror `LiquidBottomTabs`: 24 dp bevel,
/// 24 dp pull, 8 dp diffusion, 30 dp corner, 40%… but MyGo's dark plate.
library;

import 'package:shared_preferences/shared_preferences.dart';

class GlassSettings {
  // The reference bottom bar is a true Capsule (radius = height / 2), a 24 dp
  // bevel/pull, 8 dp diffusion, and 40% container. MyGo keeps its dark plate.
  static const double defaultCorner = 1;
  static const double defaultBlur = 8;
  static const double defaultHeight = 24 / 66;
  static const double defaultAmount = 24 / 66;
  static const double defaultChroma = 1;
  static const double defaultSaturation = 1.5;
  static const double defaultBrightness = 0;
  static const double defaultOpacity = 0.75;
  static const double defaultHighlight = 0;
  // The white contour on the inside of the rim: one device pixel of light plus
  // its cool bloom. It is its own dial because the contour, not the plate, is
  // what reads as "glass" at a glance, and it has to hold at any size.
  static const double defaultRim = 1;
  static const double defaultShadow = 1;
  static const bool defaultDepth = false;
  // The white/black wash behind the status bar. On by default because content
  // melts into it; off gives a bar that reads the covers straight through.
  static const bool defaultTopHaze = true;
  // The frosted pass behind the status bar, before the wash.
  static const bool defaultTopBlur = true;
  // How strong that wash is. 1 is the reference; the strip has its own dial
  // because it sits over the covers while the capsule sits over the page.
  static const double defaultTopHazeOpacity = 1;
  // The screen-edge pane: the blank page-colour ring, the inset page and the
  // refracting band along the rim. It is the heaviest thing the app draws — one
  // full-screen backdrop pass — so it gets a switch of its own rather than
  // being tied to the capsule's dials.
  static const bool defaultEdge = true;
  // How far the rim band pulls its samples inward, as a percentage of the
  // widest pull that cannot fold the band onto itself (half the band). 0 is a
  // flat bevel — the band is still there, it just stops bending.
  static const double defaultEdgePull = 86;

  static double corner = defaultCorner;
  static double blur = defaultBlur;
  static double height = defaultHeight;
  static double amount = defaultAmount;
  static double chroma = defaultChroma;
  static double saturation = defaultSaturation;
  static double brightness = defaultBrightness;
  static double opacity = defaultOpacity;
  static double highlight = defaultHighlight;
  static double rim = defaultRim;
  static double shadow = defaultShadow;
  static bool depth = defaultDepth;
  static bool topHaze = defaultTopHaze;
  static bool topBlur = defaultTopBlur;
  static double topHazeOpacity = defaultTopHazeOpacity;
  static bool edge = defaultEdge;
  static double edgePull = defaultEdgePull;

  /// Bumped whenever a value changes so the capsule rebuilds its shader.
  static int revision = 0;

  static const String _kCorner = 'mygo.glass.corner';
  static const String _kBlur = 'mygo.glass.blur';
  static const String _kHeight = 'mygo.glass.height';
  static const String _kAmount = 'mygo.glass.amount';
  static const String _kChroma = 'mygo.glass.chroma';
  static const String _kSaturation = 'mygo.glass.saturation';
  static const String _kBrightness = 'mygo.glass.brightness';
  static const String _kOpacity = 'mygo.glass.opacity';
  static const String _kHighlight = 'mygo.glass.highlight';
  static const String _kRim = 'mygo.glass.rim';
  static const String _kShadow = 'mygo.glass.shadow';
  static const String _kDepth = 'mygo.glass.depth';
  static const String _kTopHaze = 'mygo.glass.haze';
  static const String _kTopBlur = 'mygo.glass.topblur';
  static const String _kTopHazeOpacity = 'mygo.glass.hazeopacity';
  static const String _kEdge = 'mygo.glass.edge';
  static const String _kEdgePull = 'mygo.glass.edgepull';
  static const String _kRevision = 'mygo.glass.rev';
  static const int _revision = 5;

  static double _readDouble(SharedPreferences p, String key, double fallback) {
    final value = p.get(key);
    return value is num ? value.toDouble() : fallback;
  }

  static Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    // Keep whatever the user already chose. A revision bump is a schema
    // migration, not an excuse to forget every slider; only missing keys
    // fall back to the reference defaults.
    corner = _readDouble(p, _kCorner, defaultCorner);
    blur = _readDouble(p, _kBlur, defaultBlur);
    height = _readDouble(p, _kHeight, defaultHeight).clamp(0.0, 0.5);
    amount = _readDouble(p, _kAmount, defaultAmount).clamp(0.0, 1.0);
    chroma = _readDouble(p, _kChroma, defaultChroma);
    saturation = _readDouble(p, _kSaturation, defaultSaturation);
    brightness = _readDouble(p, _kBrightness, defaultBrightness);
    opacity = _readDouble(p, _kOpacity, defaultOpacity);
    highlight = _readDouble(p, _kHighlight, defaultHighlight);
    rim = _readDouble(p, _kRim, defaultRim).clamp(0.0, 1.0);
    shadow = _readDouble(p, _kShadow, defaultShadow);
    final savedDepth = p.get(_kDepth);
    depth = savedDepth is bool ? savedDepth : defaultDepth;
    final savedHaze = p.get(_kTopHaze);
    topHaze = savedHaze is bool ? savedHaze : defaultTopHaze;
    final savedTopBlur = p.get(_kTopBlur);
    topBlur = savedTopBlur is bool ? savedTopBlur : defaultTopBlur;
    topHazeOpacity = _readDouble(
      p,
      _kTopHazeOpacity,
      defaultTopHazeOpacity,
    ).clamp(0.0, 1.0);
    final savedEdge = p.get(_kEdge);
    edge = savedEdge is bool ? savedEdge : defaultEdge;
    edgePull = _readDouble(p, _kEdgePull, defaultEdgePull).clamp(0.0, 100.0);

    if ((p.getInt(_kRevision) ?? 0) != _revision) {
      // Under about half opacity there is no plate left, only the backdrop
      // seen through a lens: the capsule then goes white over the library and
      // the player bar goes black over a cover, and the two stop reading as
      // one material. Bring the plate back to the reference once; the dial
      // still goes anywhere afterwards.
      if (opacity < 0.55) opacity = defaultOpacity;
      await save();
    }
  }

  static void reset() {
    corner = defaultCorner;
    blur = defaultBlur;
    height = defaultHeight;
    amount = defaultAmount;
    chroma = defaultChroma;
    saturation = defaultSaturation;
    brightness = defaultBrightness;
    opacity = defaultOpacity;
    highlight = defaultHighlight;
    rim = defaultRim;
    shadow = defaultShadow;
    depth = defaultDepth;
    topHaze = defaultTopHaze;
    topBlur = defaultTopBlur;
    topHazeOpacity = defaultTopHazeOpacity;
    edge = defaultEdge;
    edgePull = defaultEdgePull;
    revision++;
  }

  static void bump() => revision++;

  static Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    await p.setDouble(_kCorner, corner);
    await p.setDouble(_kBlur, blur);
    await p.setDouble(_kHeight, height);
    await p.setDouble(_kAmount, amount);
    await p.setDouble(_kChroma, chroma);
    await p.setDouble(_kSaturation, saturation);
    await p.setDouble(_kBrightness, brightness);
    await p.setDouble(_kOpacity, opacity);
    await p.setDouble(_kHighlight, highlight);
    await p.setDouble(_kRim, rim);
    await p.setDouble(_kShadow, shadow);
    await p.setBool(_kDepth, depth);
    await p.setBool(_kTopHaze, topHaze);
    await p.setBool(_kTopBlur, topBlur);
    await p.setDouble(_kTopHazeOpacity, topHazeOpacity);
    await p.setBool(_kEdge, edge);
    await p.setDouble(_kEdgePull, edgePull);
    await p.setInt(_kRevision, _revision);
  }
}
