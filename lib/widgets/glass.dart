/// Loads the two runtime-effect shaders once, before the first frame, so the
/// glass never needs a "blur falls back to nothing" path. The shader contract is
/// the Flutter `ImageFilter.shader` one: a leading `vec2 u_size` and
/// `sampler2D u_texture` are filled by the engine, and every later uniform is
/// ours, starting at float index 2.
library;

import 'dart:ui' as ui;

class GlassShaders {
  static ui.FragmentProgram? blur;
  static ui.FragmentProgram? refraction;
  static ui.FragmentProgram? edge;

  static Future<void> load() async {
    blur = await ui.FragmentProgram.fromAsset('shaders/progressive_blur.frag');
    refraction = await ui.FragmentProgram.fromAsset(
      'shaders/glass_refraction.frag',
    );
    edge = await ui.FragmentProgram.fromAsset('shaders/edge_refraction.frag');
  }

  /// The screen's own rim. It samples the composited page, so the band bends
  /// whatever is under it at this frame — no copy, no snapshot. Every value is
  /// device pixels; the shader works in the filter's texture space, whose origin
  /// is the screen origin because the filter covers the screen.
  static ui.FragmentShader? edgeShader({
    required ui.Size screen,
    required double dpr,
    required double band,
    required double radius,
    required double pull,
    required double tint,
    required double rim,
    required double vibrancy,
    required double inset,
    required double shadow,
    required double topBand,
    required double spec,
  }) {
    final program = edge;
    if (program == null) return null;
    final shader = program.fragmentShader();
    shader.setFloat(2, screen.width * dpr);
    shader.setFloat(3, screen.height * dpr);
    shader.setFloat(4, band * dpr);
    shader.setFloat(5, radius * dpr);
    shader.setFloat(6, pull * dpr);
    shader.setFloat(7, tint);
    shader.setFloat(8, rim);
    shader.setFloat(9, vibrancy);
    shader.setFloat(10, inset * dpr);
    shader.setFloat(11, shadow);
    shader.setFloat(12, topBand * dpr);
    shader.setFloat(13, spec);
    return shader;
  }

  /// Peak sigma of the top bar: 24 dp, converted to device pixels by the
  /// caller and reached exactly at the window's top edge. [horizontal] selects
  /// the first or second pass of the separable gaussian.
  static ui.FragmentShader? blurShader({
    required double dpr,
    required double height,
    required bool horizontal,
  }) {
    final program = blur;
    if (program == null) return null;
    final shader = program.fragmentShader();
    shader.setFloat(2, 24.0 * dpr);
    shader.setFloat(3, height * dpr);
    shader.setFloat(4, horizontal ? 0.0 : 1.0);
    return shader;
  }

  /// Capsule geometry in device pixels. `ImageFilter.shader` supplies
  /// `u_size` as the filter input texture size and gives the shader that
  /// texture's local origin, exactly like `Lens.kt`'s `size` and `coord`. The
  /// filter input can be padded by the preceding blur, so [rect] supplies the
  /// capsule's own half size while the shader derives its centre from
  /// `u_size`. Passing a screen-global centre here would clamp every sample to
  /// the texture edge (the old grey bands).
  ///
  /// The remaining values mirror AndroidLiquidGlass `Lens.kt` / `Shaders.kt`:
  /// a configurable bevel, inward pull and seven-sample spectral split. The
  /// 8 dp diffusion is a real [ui.ImageFilter.blur] composed before this
  /// shader, not a handful of simulated taps.
  static ui.FragmentShader? refractionShader({
    required ui.Rect rect,
    required double dpr,
    double height = 24.0,
    double amount = 24.0,
    double chroma = 1.0,
    double saturation = 1.5,
    double brightness = 0.0,
    double depth = 0.0,
    double radius = 30.0,
  }) {
    final program = refraction;
    if (program == null) return null;
    final shader = program.fragmentShader();
    shader.setFloat(2, rect.center.dx * dpr);
    shader.setFloat(3, rect.center.dy * dpr);
    shader.setFloat(4, rect.width * dpr / 2);
    shader.setFloat(5, rect.height * dpr / 2);
    shader.setFloat(6, radius * dpr);
    shader.setFloat(7, height * dpr);
    shader.setFloat(8, -amount * dpr);
    shader.setFloat(9, chroma);
    shader.setFloat(10, saturation);
    shader.setFloat(11, brightness);
    shader.setFloat(12, depth);
    return shader;
  }
}
