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
  static const double defaultShadow = 1;
  static const bool defaultDepth = false;

  static double corner = defaultCorner;
  static double blur = defaultBlur;
  static double height = defaultHeight;
  static double amount = defaultAmount;
  static double chroma = defaultChroma;
  static double saturation = defaultSaturation;
  static double brightness = defaultBrightness;
  static double opacity = defaultOpacity;
  static double highlight = defaultHighlight;
  static double shadow = defaultShadow;
  static bool depth = defaultDepth;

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
  static const String _kShadow = 'mygo.glass.shadow';
  static const String _kDepth = 'mygo.glass.depth';
  static const String _kRevision = 'mygo.glass.rev';
  static const int _revision = 3;

  static double _readDouble(
    SharedPreferences p,
    String key,
    double fallback,
  ) {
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
    shadow = _readDouble(p, _kShadow, defaultShadow);
    final savedDepth = p.get(_kDepth);
    depth = savedDepth is bool ? savedDepth : defaultDepth;

    if ((p.getInt(_kRevision) ?? 0) != _revision) {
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
    shadow = defaultShadow;
    depth = defaultDepth;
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
    await p.setDouble(_kShadow, shadow);
    await p.setBool(_kDepth, depth);
    await p.setInt(_kRevision, _revision);
  }
}
