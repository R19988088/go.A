#version 320 es

// Liquid glass for the floating capsule, translated from AndroidLiquidGlass
// 2.0.0-alpha03 (`Lens.kt` + `Shaders.kt`).
//
// `ImageFilter.shader` gives the filter its own input texture, whose origin is
// the filter's local (0, 0). The reference shader likewise works in the
// component's local coordinates: `size` is the component size and
// `centeredCoord = coord - size / 2`. Sampling the screen-global coordinate
// here made every row read the bottom edge of the texture, which is what
// produced the horizontal grey bands.
//
// The diffusion is a real `ImageFilter.blur` composed *before* this shader,
// exactly as `vibrancy() + blur(8dp) + lens(24dp, 24dp)` reads in the reference.
// The earlier 7x7 in-shader taps were a simulation: on a hard cover edge they
// left seven vertical steps, which is not the reference's gaussian.
//
// Only the outer `u_height` bevel refracts. The pull peaks at the rim and falls
// to zero with circleMap; the gradient is the reference's exact rounded-rect
// gradient, including the straight top/bottom edges.
#include <flutter/runtime_effect.glsl>

uniform vec2 u_size;          // filter input texture size, device px
uniform sampler2D u_texture;  // filter input texture (engine)
uniform vec2 u_center;        // capsule centre, screen device px
uniform vec2 u_half;          // capsule half width / height, device px
uniform float u_radius;       // corner radius, device px
uniform float u_height;       // bevel height, device px
uniform float u_amount;       // rim pull, device px, negative = inward
uniform float u_chroma;       // 0..1 spectral split
uniform float u_saturation;   // vibrancy, 1 = neutral
uniform float u_brightness;   // colorControls brightness offset, 0 = neutral
uniform float u_depth;        // 0/1 depth term

out vec4 frag_color;

float roundedRectDistance(vec2 p, vec2 halfSize, float radius) {
  vec2 q = abs(p) - halfSize + radius;
  return min(max(q.x, q.y), 0.0) + length(max(q, vec2(0.0))) - radius;
}

vec2 roundedRectGradient(vec2 p, vec2 halfSize, float radius) {
  vec2 cornerCoord = abs(p) - (halfSize - vec2(radius));
  if (cornerCoord.x >= 0.0 || cornerCoord.y >= 0.0) {
    vec2 outside = max(cornerCoord, vec2(0.0));
    if (length(outside) < 1e-5) return vec2(0.0);
    return sign(p) * normalize(outside);
  }
  float gradX = step(cornerCoord.y, cornerCoord.x);
  return sign(p) * vec2(gradX, 1.0 - gradX);
}

float circleMap(float x) {
  return 1.0 - sqrt(max(0.0, 1.0 - x * x));
}

vec2 flipped(vec2 uv) {
#if defined(IMPELLER_TARGET_OPENGLES) || defined(IMPELLER_GLES)
  return vec2(uv.x, 1.0 - uv.y);
#else
  return uv;
#endif
}

vec4 sampleBackdrop(vec2 pixel, vec2 size) {
  vec2 uv = flipped(clamp(pixel / size, vec2(0.0), vec2(1.0)));
  vec4 texel = texture(u_texture, uv);
  // A displaced sample can land outside the layer this filter was given. That
  // texel has no colour, and `base.a = 1` below would then paint it solid
  // black — which is what a 46 dp bead showed along its top rim. Keep the
  // surface clear instead of black.
  return texel.a > 0.004 ? texel : vec4(vec3(1.0), 1.0);
}

void main() {
  vec2 size = max(u_size, vec2(1.0));
  // `FlutterFragCoord` is screen-global here, and the composited blur gives
  // this shader a full-screen input whose origin is the screen origin. So the
  // capsule-local coordinate is only for the SDF/gradient; the sample stays
  // in screen coordinates.
  vec2 coord = FlutterFragCoord().xy;
  vec2 p = coord - u_center;

  // A capsule's radius is half its height; the dial can still make it smaller.
  float radius = min(u_radius, min(u_half.x, u_half.y));
  float dist = roundedRectDistance(p, u_half, radius);
  float gradRadius = min(radius * 1.5, min(u_half.x, u_half.y));
  vec2 grad = roundedRectGradient(p, u_half, gradRadius);
  if (u_depth > 0.5 && length(p) > 1.0) {
    grad = normalize(grad + normalize(p));
  }

  float pull = 0.0;
  if (-dist < u_height) {
    // circleMap(1 - (-sd)/height) is 1 at the rim and 0 at the inner edge of
    // the bevel. u_amount is negative, so the sample moves inward.
    pull = circleMap(1.0 - max(-dist, 0.0) / max(u_height, 1.0)) * u_amount;
  }

  // Reference: content.eval(coord + d * grad). `coord` is already the filter
  // texture coordinate, so the refracted sample is screen-global too.
  vec2 refracted = coord + pull * grad;
  float dispersion =
      u_chroma * ((p.x * p.y) / max(u_half.x * u_half.y, 1.0));

  vec4 base = sampleBackdrop(refracted, size);

  if (abs(dispersion) > 0.002) {
    vec2 dispersed = pull * grad * dispersion;
    vec4 red = sampleBackdrop(refracted + dispersed, size);
    vec4 orange = sampleBackdrop(refracted + dispersed * 0.6667, size);
    vec4 yellow = sampleBackdrop(refracted + dispersed * 0.3333, size);
    vec4 green = sampleBackdrop(refracted, size);
    vec4 cyan = sampleBackdrop(refracted - dispersed * 0.3333, size);
    vec4 blue = sampleBackdrop(refracted - dispersed * 0.6667, size);
    vec4 purple = sampleBackdrop(refracted - dispersed, size);

    vec4 spectral = vec4(0.0);
    spectral += vec4(red.r / 3.5, 0.0, 0.0, red.a / 7.0);
    spectral += vec4(orange.r / 3.5, orange.g / 7.0, 0.0, orange.a / 7.0);
    spectral += vec4(yellow.r / 3.5, yellow.g / 3.5, 0.0, yellow.a / 7.0);
    spectral += vec4(0.0, green.g / 3.5, 0.0, green.a / 7.0);
    spectral += vec4(0.0, cyan.g / 3.5, cyan.b / 3.0, cyan.a / 7.0);
    spectral += vec4(0.0, 0.0, blue.b / 3.0, blue.a / 7.0);
    spectral += vec4(purple.r / 7.0, 0.0, purple.b / 3.0, purple.a / 7.0);

    base = mix(base, spectral, min(abs(dispersion), 1.0));
  }
  base.a = 1.0;

  // `vibrancy()` from the reference is ColorMatrix saturation 1.5.
  float luma = dot(base.rgb, vec3(0.213, 0.715, 0.072));
  base.rgb = mix(vec3(luma), base.rgb, u_saturation);
  // `colorControls(brightness = …)` from the reference adds this offset.
  base.rgb = clamp(base.rgb + vec3(u_brightness), 0.0, 1.0);

  frag_color = vec4(base.rgb, 1.0);
}
