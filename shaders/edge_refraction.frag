#version 320 es

// The page's own edge as one slab of glass, not a copy of the page.
//
// The page sits inset from the screen, so the bevel is measured from the page
// rect: everything outside it is the blank page-colour ring and is left alone.
// Inside, the sample point slides toward the page centre by
// `u_pull * (1 - t)^2`, t = depth into the bevel over its width, so the content
// is squeezed against the edge and the map never folds back on itself: its
// steepest slope is 2 * u_pull / u_band, and u_pull is kept below half the band.
// A circleMap-style profile has infinite slope at the rim and folds there,
// which is what put a second, displaced copy of the page along the edge.
//
// The diffusion and the spectral split ride the same profile, so the band reads
// as thickness rather than as a smeared overlay.
#include <flutter/runtime_effect.glsl>

uniform vec2 u_size;        // filter input texture, device px
uniform sampler2D u_texture;
uniform vec2 u_screen;      // screen size, device px
uniform float u_band;       // bevel width in from the page edge, device px
uniform float u_radius;     // page corner radius, device px
uniform float u_pull;       // inward pull at the page edge, device px
uniform float u_chroma;     // spectral split, 0..1
uniform float u_blur;       // diffusion at the page edge, device px
uniform float u_tint;       // white film at the page edge, 0..1
uniform float u_rim;        // one-pixel rim light, 0..1
uniform float u_vibrancy;   // saturation, 1 = neutral
uniform float u_inset;      // blank ring between screen edge and page, device px
uniform float u_shadow;     // inner shadow at the page edge, 0..1

out vec4 frag_color;

float roundedRectDistance(vec2 p, vec2 halfSize, float radius) {
  vec2 q = abs(p) - halfSize + radius;
  return min(max(q.x, q.y), 0.0) + length(max(q, vec2(0.0))) - radius;
}

// Points away from the rounded rect, the same gradient the capsule shader uses.
vec2 roundedRectNormal(vec2 p, vec2 halfSize, float radius) {
  vec2 cornerCoord = abs(p) - (halfSize - vec2(radius));
  if (cornerCoord.x >= 0.0 || cornerCoord.y >= 0.0) {
    vec2 outside = max(cornerCoord, vec2(0.0));
    if (length(outside) < 1e-5) return sign(p);
    return sign(p) * normalize(outside);
  }
  float gradX = step(cornerCoord.y, cornerCoord.x);
  return sign(p) * vec2(gradX, 1.0 - gradX);
}

vec2 flipped(vec2 uv) {
#if defined(IMPELLER_TARGET_OPENGLES) || defined(IMPELLER_GLES)
  return vec2(uv.x, 1.0 - uv.y);
#else
  return uv;
#endif
}

vec4 sampleBackdrop(vec2 pixel) {
  vec2 uv = flipped(clamp(pixel / max(u_size, vec2(1.0)), vec2(0.0), vec2(1.0)));
  return texture(u_texture, uv);
}

void main() {
  vec2 screen = max(u_screen, vec2(1.0));
  vec2 halfSize = screen * 0.5;
  vec2 coord = FlutterFragCoord().xy;
  vec2 p = coord - halfSize;

  // The glass rim belongs to the page: the ring outside it keeps the page
  // colour the frame painted, and nothing is refracted there.
  vec2 pageHalf = max(halfSize - vec2(u_inset), vec2(1.0));
  float radius = min(u_radius, min(pageHalf.x, pageHalf.y));
  float inside = -roundedRectDistance(p, pageHalf, radius);
  if (inside <= 0.0 || inside >= u_band) {
    // Nothing to do: srcOver leaves the pixels exactly as painted.
    frag_color = vec4(0.0);
    return;
  }

  float t = clamp(inside / max(u_band, 1.0), 0.0, 1.0);
  float falloff = (1.0 - t) * (1.0 - t);
  vec2 inward = -roundedRectNormal(p, pageHalf, radius);

  vec2 base = coord + inward * (u_pull * falloff);
  float span = u_blur * falloff;
  float split = u_chroma * u_pull * falloff * 0.05;

  vec4 near = sampleBackdrop(base + inward * span);
  vec4 far = sampleBackdrop(base - inward * span);
  vec4 red = sampleBackdrop(base + inward * (span + split));
  vec4 redOut = sampleBackdrop(base + inward * (split - span));
  vec4 blue = sampleBackdrop(base + inward * (span - split));
  vec4 blueOut = sampleBackdrop(base - inward * (span + split));

  vec3 color = vec3(
    (red.r + redOut.r) * 0.5,
    (near.g + far.g) * 0.5,
    (blue.b + blueOut.b) * 0.5
  );

  float luma = dot(color, vec3(0.2126, 0.7152, 0.0722));
  color = mix(vec3(luma), color, mix(1.0, u_vibrancy, falloff));
  // The film thickens toward the edge, so the ring of page colour stays clean.
  color = mix(color, vec3(1.0), u_tint * falloff);
  // The slab's edge has to read even where the page under it is blank: the
  // inner shadow gives the thickness, the rim light the highlight.
  color *= 1.0 - u_shadow * falloff * falloff;
  color += vec3(u_rim * (1.0 - smoothstep(0.0, 2.0, max(inside, 0.0))));

  float alpha = (1.0 - smoothstep(u_band - 1.5, u_band, inside)) *
      smoothstep(0.0, 1.5, inside);
  // Premultiplied, as every engine fragment output is: with a straight alpha
  // the fading edges divided the colour by a near-zero alpha and drew a
  // one-pixel bright line along the bevel.
  frag_color = vec4(clamp(color, 0.0, 1.0) * alpha, alpha);
}
