/// Turns a cover into the colours of a page.
///
/// The pixels are cut into clusters in OKLab — a perceptually even space, so red
/// and blue are weighted the way the eye sees them — and the cluster that carries
/// the most colour at a usable lightness becomes the page's hue. The ground is
/// that hue pushed back to a pastel at a fixed lightness, so every song gets a
/// different tint but the same readable contrast; the ink is the same hue pushed
/// down to near black. A grey cover stays grey: no hue is invented for it.
///
/// Pure Dart (no widgets), so the maths can be checked off-device.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/painting.dart';

class CoverColors {
  const CoverColors({
    required this.bg,
    required this.fog,
    required this.ink,
    required this.muted,
    required this.faint,
  });

  final Color bg;
  final Color fog;
  final Color ink;
  final Color muted;
  final Color faint;

  /// Used before a cover has decoded, and for a song without one.
  static const CoverColors fallback = CoverColors(
    bg: Color(0xFFDCC9D0),
    fog: Color(0xFFE7DADD),
    ink: Color(0xFF241E20),
    muted: Color(0xFF6C6467),
    faint: Color(0xFF9A9195),
  );
}

const int _k = 5;
const int _iterations = 9;

CoverColors paletteFromRgba(Uint8List rgba, int width, int height, int seed) {
  final points = <List<double>>[];
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final i = (y * width + x) * 4;
      if (rgba[i + 3] < 240) continue;
      points.add(_toLab(rgba[i] / 255.0, rgba[i + 1] / 255.0, rgba[i + 2] / 255.0));
    }
  }
  if (points.isEmpty) return CoverColors.fallback;

  final k = math.min(_k, math.max(2, points.length ~/ 12));
  final clusters = _kMeans(points, k, seed);
  final total = clusters.fold<double>(0, (sum, c) => sum + c.weight).clamp(1.0, 1e9);

  // A candidate has to be a colour, not the white page or the black frame around
  // it: middling lightness, some chroma. The one that is both common and coloured
  // enough becomes the song's hue.
  final candidates = clusters
      .where((c) => c.l >= 0.18 && c.l <= 0.92 && c.c >= 0.012)
      .toList(growable: false);
  _Cluster? best;
  var score = -1.0;
  for (final c in candidates) {
    final s = math.pow(c.weight / total, 0.55).toDouble() *
        math.pow(c.c, 1.45).toDouble();
    if (s > score) {
      score = s;
      best = c;
    }
  }
  best ??= clusters.reduce(
    (a, b) => (a.l - 0.55).abs() <= (b.l - 0.55).abs() ? a : b,
  );

  final chroma = best.c;
  final hue = best.h;
  final tinted = chroma >= 0.008;

  final bg = _oklch(
    0.862,
    tinted ? chroma * 0.55 : 0.0,
    hue,
    min: 0.012,
    max: 0.058,
  );
  final fog = _oklch(
    0.913,
    tinted ? chroma * 0.34 : 0.0,
    hue,
    min: 0.007,
    max: 0.048,
  );
  final ink = _oklch(
    0.205,
    tinted ? math.min(chroma * 0.18, 0.016) : 0.0,
    hue,
  );
  final muted = _oklch(
    0.50,
    tinted ? math.min(chroma * 0.25, 0.018) : 0.0,
    hue,
  );
  final faint = _oklch(
    0.665,
    tinted ? math.min(chroma * 0.20, 0.014) : 0.0,
    hue,
  );
  return CoverColors(bg: bg, fog: fog, ink: ink, muted: muted, faint: faint);
}

/// Hue of a name, for a song with no cover to read.
CoverColors paletteFromSeed(String seed) {
  final hue = (seed.hashCode & 0x7fffffff) % 360;
  return CoverColors(
    bg: _oklch(0.862, 0.026, hue.toDouble()),
    fog: _oklch(0.913, 0.016, hue.toDouble()),
    ink: _oklch(0.205, 0.012, hue.toDouble()),
    muted: CoverColors.fallback.muted,
    faint: CoverColors.fallback.faint,
  );
}

/// How bright the strip under the status bar is, 0..1, so the icons can flip.
///
/// The hero crops and zooms the square cover, so the top of the screen shows
/// the band a little below the image's own top edge, not row zero.
double topBrightness(Uint8List rgba, int width, int height) {
  final from = (height * 0.06).floor();
  final to = math.max(from + 1, (height * 0.20).floor());
  var sum = 0.0;
  var n = 0;
  for (var y = from; y < to; y++) {
    for (var x = (width * 0.15).floor(); x < (width * 0.85).floor(); x += 2) {
      final i = (y * width + x) * 4;
      sum += (0.299 * rgba[i] + 0.587 * rgba[i + 1] + 0.114 * rgba[i + 2]) /
          255.0;
      n++;
    }
  }
  return n == 0 ? 1.0 : sum / n;
}

/* ------------------------------------------------------------- clusters -- */

class _Cluster {
  _Cluster(this.l, this.a, this.b, this.weight);

  final double l;
  final double a;
  final double b;
  final double weight;

  double get c => math.sqrt(a * a + b * b);

  double get h {
    final deg = math.atan2(b, a) * 180 / math.pi;
    return (deg + 360) % 360;
  }
}

List<_Cluster> _kMeans(List<List<double>> points, int k, int seed) {
  final rnd = math.Random(seed);

  // Anchor on the most colourful pixel so a small red signature does not get
  // lost among a sea of grey, then spread the rest the k-means++ way.
  var anchor = points.first;
  var bestChroma = -1.0;
  for (final p in points) {
    final c = math.sqrt(p[1] * p[1] + p[2] * p[2]);
    if (c > bestChroma) {
      bestChroma = c;
      anchor = p;
    }
  }
  final centers = <List<double>>[List<double>.from(anchor)];
  final distances = List<double>.generate(
    points.length,
    (i) => _d2(points[i], centers[0]),
  );
  while (centers.length < k) {
    var next = 0;
    var best = -1.0;
    for (var i = 0; i < points.length; i++) {
      final v = distances[i] * (0.85 + rnd.nextDouble() * 0.3);
      if (v > best) {
        best = v;
        next = i;
      }
    }
    centers.add(List<double>.from(points[next]));
    for (var i = 0; i < points.length; i++) {
      final d = _d2(points[i], centers.last);
      if (d < distances[i]) distances[i] = d;
    }
  }

  final groups = List<List<List<double>>>.generate(k, (_) => <List<double>>[]);
  for (var it = 0; it < _iterations; it++) {
    for (final g in groups) {
      g.clear();
    }
    for (final p in points) {
      var bi = 0;
      var bd = double.infinity;
      for (var j = 0; j < centers.length; j++) {
        final d = _d2(p, centers[j]);
        if (d < bd) {
          bd = d;
          bi = j;
        }
      }
      groups[bi].add(p);
      // Move the centre a step at a time, so a big cluster does not yank it
      // across the space and leave the others stranded.
      final c = centers[bi];
      final n = groups[bi].length;
      c[0] += (p[0] - c[0]) / n;
      c[1] += (p[1] - c[1]) / n;
      c[2] += (p[2] - c[2]) / n;
    }
  }

  return <_Cluster>[
    for (final g in groups)
      if (g.isNotEmpty)
        _Cluster(
          g.fold<double>(0, (s, p) => s + p[0]) / g.length,
          g.fold<double>(0, (s, p) => s + p[1]) / g.length,
          g.fold<double>(0, (s, p) => s + p[2]) / g.length,
          g.length.toDouble(),
        ),
  ];
}

double _d2(List<double> p, List<double> c) {
  final l = p[0] - c[0];
  final a = p[1] - c[1];
  final b = p[2] - c[2];
  return l * l + a * a + b * b;
}

/* -------------------------------------------------------------- colour -- */

List<double> _toLab(double r, double g, double b) {
  final lr = _linear(r);
  final lg = _linear(g);
  final lb = _linear(b);
  final l = _cbrt(0.4121656120 * lr + 0.5362752080 * lg + 0.0514575653 * lb);
  final m = _cbrt(0.2118591070 * lr + 0.6807189584 * lg + 0.1074065790 * lb);
  final s = _cbrt(0.0883097947 * lr + 0.2818474174 * lg + 0.6302613616 * lb);
  return <double>[
    0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
    1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
    0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s,
  ];
}

Color _oklch(
  double l,
  double c,
  double hDeg, {
  double? min,
  double? max,
}) {
  final chroma = min == null ? c : c.clamp(min, max!).toDouble();
  final a = chroma * math.cos(hDeg * math.pi / 180);
  final b = chroma * math.sin(hDeg * math.pi / 180);
  final l3 = l + 0.3963377774 * a + 0.2158037573 * b;
  final m3 = l - 0.1055613458 * a - 0.0638541728 * b;
  final s3 = l - 0.0894841775 * a - 1.2914855480 * b;
  final lv = l3 * l3 * l3;
  final mv = m3 * m3 * m3;
  final sv = s3 * s3 * s3;
  final r = 4.0767416621 * lv - 3.3077115913 * mv + 0.2309699292 * sv;
  final g = -1.2684380046 * lv + 2.6097574011 * mv - 0.3413193965 * sv;
  final bl = -0.0041960863 * lv - 0.7034186147 * mv + 1.7076147010 * sv;
  return Color.fromARGB(
    255,
    _byte(_encode(r)),
    _byte(_encode(g)),
    _byte(_encode(bl)),
  );
}

double _linear(double c) =>
    c <= 0.04045 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();

double _encode(double c) {
  final v = c.clamp(0.0, 1.0);
  return v <= 0.0031308
      ? 12.92 * v
      : 1.055 * math.pow(v, 1 / 2.4).toDouble() - 0.055;
}

double _cbrt(double v) => math.pow(v, 1 / 3).toDouble();

int _byte(double v) => (v.clamp(0.0, 1.0) * 255).round();
