/// The cover, decoded once: its colours for the page, a brightness reading for
/// the status bar, and the image provider the hero blurs on the GPU.
library;

import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/painting.dart';

import '../data/images.dart';
import 'cover_palette.dart';

import 'cover_palette.dart';

class CoverSkin {
  const CoverSkin({
    required this.colors,
    required this.topLight,
    required this.provider,
  });

  final CoverColors colors;
  final bool topLight;
  final ImageProvider? provider;
}

class CoverSkinStore {
  static const int _sample = 72;
  static final Map<String, CoverSkin> _cache = <String, CoverSkin>{};

  /// The best answer available right now: the loaded skin, or a tint from the
  /// name, so the first frame is already the right family of colour.
  static CoverSkin cached(String? url, String seed) {
    if (url == null || url.isEmpty) return _fallback(seed);
    return _cache[url] ?? _fallback(seed);
  }

  static Future<CoverSkin> load(String? url, String seed) async {
    if (url == null || url.isEmpty) return _fallback(seed);
    final hit = _cache[url];
    if (hit != null) return hit;

    // The hero draws with this provider whether or not the sample decoding
    // succeeds, so a slow or odd file can never leave the top half empty.
    // It must carry the same headers and cache as every other cover: the
    // CDN 403s a bare Dart request.
    final provider = CachedNetworkImageProvider(
      url,
      cacheManager: MyGoImages.manager,
      headers: MyGoImages.headers,
    );
    try {
      // Go through the same cache the hero reads from: one download, and by
      // the time the colours arrive the file is already on disk.
      final file = await MyGoImages.manager
          .getSingleFile(url)
          .timeout(const Duration(seconds: 12));
      final bytes = await file.readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes, targetWidth: _sample);
      final frame = await codec.getNextFrame();
      final image = frame.image;
      codec.dispose();

      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (data == null) return _fallback(seed, provider);
      final rgba = data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );
      final w = image.width;
      final h = image.height;

      final skin = CoverSkin(
        colors: paletteFromRgba(rgba, w, h, url.hashCode),
        topLight: topBrightness(rgba, w, h) > 0.55,
        provider: provider,
      );
      _cache[url] = skin;
      return skin;
    } catch (_) {
      return _fallback(seed, provider);
    }
  }

  static CoverSkin _fallback(String seed, [ImageProvider? provider]) => CoverSkin(
    colors: paletteFromSeed(seed),
    topLight: true,
    provider: provider,
  );
}

/// Convenience for widgets: the RGBA bytes of a 72 px sample.
Uint8List rgbaOf(ui.Image image, ByteData? data) {
  if (data == null) return Uint8List(0);
  return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
}
