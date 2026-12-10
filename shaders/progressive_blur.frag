#version 320 es

// Uniform frost for the top edge.
//
// The engine binds the first uniform to the captured backdrop size and the
// first sampler to the backdrop itself. This is one axis of a separable
// Gaussian: the caller composes a horizontal and a vertical pass. Sigma is the
// same right across the block — the strip has to read as one pane of frosted
// glass, not as a blur that thins downwards — and only the last quarter lets
// go, so the pane has no hard bottom edge to catch the eye.
#include <flutter/runtime_effect.glsl>

uniform vec2 u_size;        // backdrop texture size, device px (engine)
uniform sampler2D u_texture; // backdrop (engine)
uniform float u_sigma;       // sigma across the block, device px
uniform float u_height;      // block height, device px
uniform float u_axis;        // 0 horizontal, 1 vertical

out vec4 frag_color;

const int TAPS = 19;
const float STEP = 0.25;

void main() {
  vec2 size = max(u_size, vec2(1.0));
  vec2 uv = FlutterFragCoord().xy / size;
  float y = uv.y * size.y;
  float t = clamp(y / max(u_height, 1.0), 0.0, 1.0);
  // Strongest exactly at the window's top edge and easing down, so the far top
  // is the most melted part of the page and the frost has let go by the bar's
  // foot.
  float sigma = u_sigma * pow(1.0 - t, 1.15);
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
    // Gaussian weights, sampled at a quarter of a sigma so two composited
    // passes give a smooth falloff instead of a handful of ghost copies.
    float weight = exp(-0.5 * fi * fi);
    vec2 offset = u_axis < 0.5
        ? vec2(fi * sigma / size.x, 0.0)
        : vec2(0.0, fi * sigma / size.y);
    vec2 sampleUv = uv + offset;
    // Reflected at the pane's edges instead of clamped. The top row is the
    // blur's peak, and clamping there would average it against nothing but
    // itself — the first rows then come out as a copy of the sharp edge, which
    // is exactly the unblurred band the top edge kept showing. A mirror gives
    // the gaussian a body to average on that side, so the very top melts like
    // the rest.
    sampleUv.x = 1.0 - abs(1.0 - abs(sampleUv.x));
    sampleUv.y = 1.0 - abs(1.0 - abs(sampleUv.y));
#if defined(IMPELLER_TARGET_OPENGLES) || defined(IMPELLER_GLES)
    sampleUv.y = 1.0 - sampleUv.y;
#endif
    sum += texture(u_texture, sampleUv) * weight;
    total += weight;
  }
  frag_color = sum / total;
}
