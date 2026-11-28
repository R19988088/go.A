#version 320 es

// Progressive blur for the white top edge.
//
// The engine binds the first uniform to the captured backdrop size and the
// first sampler to the backdrop itself. This is one axis of a separable
// Gaussian: the caller composes a horizontal and a vertical pass. Sigma is
// strongest at the very top and decays to zero at the bottom of the bar, so
// content melts into the white instead of being cut off by it.
#include <flutter/runtime_effect.glsl>

uniform vec2 u_size;        // backdrop texture size, device px (engine)
uniform sampler2D u_texture; // backdrop (engine)
uniform float u_sigma;       // peak sigma at the top, device px
uniform float u_height;      // bar height, device px
uniform float u_axis;        // 0 horizontal, 1 vertical

out vec4 frag_color;

const int TAPS = 19;
const float STEP = 1.0 / 3.0;

void main() {
  vec2 size = max(u_size, vec2(1.0));
  vec2 uv = FlutterFragCoord().xy / size;
  float y = uv.y * size.y;
  float t = clamp(y / max(u_height, 1.0), 0.0, 1.0);
  // Top strongest, fading to nothing where the white film is already gone.
  float sigma = u_sigma * pow(1.0 - t, 1.6);
  if (sigma < 0.05) {
#if defined(IMPELLER_TARGET_OPENGLES) || defined(IMPELLER_GLES)
    frag_color = texture(u_texture, vec2(uv.x, 1.0 - uv.y));
#else
    frag_color = texture(u_texture, uv);
#endif
    return;
  }

  vec4 sum = vec4(0.0);
  float total = 0.0;
  for (int i = -9; i <= 9; i++) {
    float fi = float(i) * STEP;
    // Gaussian weights, sampled at a third of a sigma so two composited
    // passes give a smooth falloff instead of a handful of ghost copies.
    float weight = exp(-0.5 * fi * fi);
    vec2 offset = u_axis < 0.5
        ? vec2(fi * sigma / size.x, 0.0)
        : vec2(0.0, fi * sigma / size.y);
    vec2 sampleUv = clamp(uv + offset, vec2(0.0), vec2(1.0));
#if defined(IMPELLER_TARGET_OPENGLES) || defined(IMPELLER_GLES)
    sampleUv.y = 1.0 - sampleUv.y;
#endif
    sum += texture(u_texture, sampleUv) * weight;
    total += weight;
  }
  frag_color = sum / total;
}
