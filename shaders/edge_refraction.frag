#version 320 es

// The page's own edge, seen as one pane of glass with a polished bevel. This
// paints over the whole screen, so the page interior is the common case: it is
// rejected with two axis-aligned rectangle tests before the rounded-rect SDF
// runs, and writes transparent without taking a single texture tap. Only the
// band itself evaluates the SDF and samples the backdrop.
//
// The band is one width the whole way round, corners included: the normal turns
// through the corner arcs so the bevel reads as a single piece of glass rather
// than four strips with seams.
//
// FlutterFragCoord is screen-global device pixels and the filter's input is the
// whole composited backdrop, so the SDF and the samples all live in screen
// space. u_size is that input's extent.

#include <flutter/runtime_effect.glsl>

uniform vec2 u_size;      // filter input texture, device px
uniform sampler2D u_texture;
uniform vec2 u_screen;    // screen, device px
uniform float u_band;     // bevel width, device px
uniform float u_radius;   // page corner radius, device px
uniform float u_pull;     // inward pull at the page edge, device px
uniform float u_tint;     // white film on the bevel
uniform float u_rim;      // 1px rim light
uniform float u_vibrancy;
uniform float u_inset;    // blank ring between screen and page
uniform float u_shadow;   // inner edge shading
uniform float u_topBand;  // band on the top edge, device px (kept equal)
uniform float u_spec;     // diagonal glint on the rim

out vec4 frag_color;

float roundedRectDistance(vec2 p, vec2 halfSize, float radius) {
  vec2 q = abs(p) - halfSize + vec2(radius);
  return min(max(q.x, q.y), 0.0) + length(max(q, vec2(0.0))) - radius;
}

vec2 roundedRectNormal(vec2 p, vec2 halfSize, float radius) {
  vec2 q = abs(p) - halfSize + vec2(radius);
  if (q.x > 0.0 && q.y > 0.0) {
    return normalize(sign(p) * max(q, vec2(0.0)));
  }
  if (q.x > q.y) {
    return vec2(sign(p.x), 0.0);
  }
  return vec2(0.0, sign(p.y));
}

vec2 flipped(vec2 uv) {
#ifdef IMPELLER_TARGET_OPENGLES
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
  vec2 coord = FlutterFragCoord().xy;

  // The blank ring around the page, and everything outside it.
  vec2 pageMin = vec2(u_inset);
  vec2 pageMax = screen - vec2(u_inset);
  if (coord.x <= pageMin.x || coord.x >= pageMax.x ||
      coord.y <= pageMin.y || coord.y >= pageMax.y) {
    frag_color = vec4(0.0); return;
  }

  // Deeper than the widest band anywhere: untouched page, skip the SDF.
  float maxBand = max(u_band, u_topBand);
  vec2 innerMin = pageMin + vec2(maxBand);
  vec2 innerMax = pageMax - vec2(maxBand);
  if (coord.x > innerMin.x && coord.x < innerMax.x &&
      coord.y > innerMin.y && coord.y < innerMax.y) {
    frag_color = vec4(0.0); return;
  }

  vec2 halfSize = screen * 0.5;
  vec2 p = coord - halfSize;
  vec2 pageHalf = max(halfSize - vec2(u_inset), vec2(1.0));
  float radius = min(u_radius, min(pageHalf.x, pageHalf.y));

  vec2 inward = -roundedRectNormal(p, pageHalf, radius);
  float topness = smoothstep(0.15, 0.85, inward.y);
  float band = mix(u_band, u_topBand, topness);

  float inside = -roundedRectDistance(p, pageHalf, radius);
  if (inside <= 0.0 || inside >= band) {
    frag_color = vec4(0.0); return;
  }

  float t = clamp(inside / band, 0.0, 1.0);
  // Reaches across the whole bevel instead of dying within the first few dp:
  // the film and the sheen have to still be there where the band meets the
  // page, or the glass reads as a hairline along the edge rather than a bevel.
  float falloff = pow(1.0 - t, 1.35);

  // The bevel magnifies the strip of page just inside the rim instead of
  // squeezing a deep neighbourhood into it. The sample runs from the pull
  // depth at the rim to zero at the inner edge, so the cover's own edge is
  // stretched out into the glass. The map never turns round: no fold, no
  // mirror copy of the page, and the inner edge lands on its own pixel.
  float pull = u_pull * (band / max(u_band, 1.0));
  float stretch = 1.0 - t;
  vec2 base = coord + inward * (pull * stretch);

  // One tap. The bevel is clear glass, not frosted: the pull alone bends the
  // page, and the rim, tint and glint are all analytic. A second tap is the
  // difference between a free edge and a dropped frame on a phone GPU.
  //
  // The backdrop arrives with its straight colour in rgb; its alpha is not a
  // usable coverage value here (an opaque page still reports zero), so the
  // band carries its own opacity: the page under it is always opaque inside
  // the SDF, and only the inner edge fades to let the page seam in.
  vec3 color = sampleBackdrop(base).rgb;

  color = mix(color, vec3(1.0), u_tint * falloff);
  // The split fades with the bevel, so the inner edge of the band is the
  // page's own pixel: a constant boost left a faint colour step there.
  color = mix(
    vec3(dot(color, vec3(0.299, 0.587, 0.114))),
    color,
    mix(1.0, u_vibrancy, falloff)
  );

  // Light from the top left: the top-left corner catches a bright glint and
  // the top and left edges get a softer sheen.
  float key = max(dot(inward, vec2(0.62, 0.78)), 0.0);
  float glint = pow(key, 3.0) * u_spec * falloff * smoothstep(0.0, 2.5, inside);
  color += vec3(0.92, 0.96, 1.0) * glint;

  // The rim light is a dial, not decoration: at zero the band meets the page
  // with only its alpha fade, so no white line draws a frame around the page.
  color += vec3(u_rim) * (1.0 - smoothstep(0.0, 2.0, max(inside, 0.0)));
  color *= 1.0 - u_shadow * pow(1.0 - t, 2.2);

  float alpha = smoothstep(0.0, 1.5, inside);
  frag_color = vec4(clamp(color, 0.0, 1.0) * alpha, alpha);
}
