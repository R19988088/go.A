/// Cover art with the exact seed-gradient fallback the Compose build used:
/// the wash comes from the item id (Java string hash), so a missing cover is
/// never a grey block, and it is memoised per seed instead of per frame.
library;

import 'dart:ui' show ImageFilter;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/widgets.dart';

import '../data/format.dart';
import '../data/images.dart';

final Map<String, List<Color>> _washCache = <String, List<Color>>{};

List<Color> seedColors(String seed) {
  return _washCache.putIfAbsent(seed, () {
    final h = javaStringHash(seed) & 0x7fffffff;
    final a = HSVColor.fromAHSV(1, (h % 360).toDouble(), 0.35, 0.92).toColor();
    final b = HSVColor.fromAHSV(
      1,
      ((h ~/ 7) % 360).toDouble(),
      0.45,
      0.72,
    ).toColor();
    return <Color>[a, b];
  });
}

class CoverArt extends StatelessWidget {
  const CoverArt({
    super.key,
    required this.url,
    required this.seed,
    this.size,
    this.width,
    this.height,
    this.radius = 10,
    this.circle = false,
    this.decodeWidth = 400,
  });

  final String? url;
  final String seed;
  final double? size;
  final double? width;
  final double? height;
  final double radius;
  final bool circle;
  final int decodeWidth;

  @override
  Widget build(BuildContext context) {
    final child = RepaintBoundary(
      child: ClipRRect(
        borderRadius: circle
            ? BorderRadius.circular(999)
            : BorderRadius.circular(radius),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: seedColors(seed)),
          ),
          child: SizedBox(
            width: double.infinity,
            height: double.infinity,
            child: (url != null && url!.isNotEmpty)
                ? CachedNetworkImage(
                    imageUrl: url!,
                    cacheManager: MyGoImages.manager,
                    httpHeaders: MyGoImages.headers,
                    memCacheWidth: decodeWidth,
                    fit: BoxFit.cover,
                    fadeInDuration: Duration.zero,
                    fadeOutDuration: Duration.zero,
                    placeholder: (_, _) => const SizedBox.shrink(),
                    errorWidget: (_, _, _) => const SizedBox.shrink(),
                  )
                : const SizedBox.shrink(),
          ),
        ),
      ),
    );
    if (size != null) return SizedBox.square(dimension: size, child: child);
    return SizedBox(
      width: width ?? double.infinity,
      height: height ?? double.infinity,
      child: child,
    );
  }
}

/// The blurred cover that bleeds out from the hero into the page background.
class CoverWash extends StatelessWidget {
  const CoverWash({
    super.key,
    required this.cover,
    required this.height,
    required this.tint,
    required this.strength,
  });

  final String? cover;
  final double height;
  final Color tint;
  final double strength;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: ClipRect(
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              if (cover != null && cover!.isNotEmpty)
                ImageFiltered(
                  imageFilter: ImageFilter.blur(sigmaX: 56, sigmaY: 56),
                  child: Opacity(
                    opacity: strength,
                    child: CachedNetworkImage(
                      imageUrl: cover!,
                      cacheManager: MyGoImages.manager,
                      httpHeaders: MyGoImages.headers,
                      memCacheWidth: 360,
                      fit: BoxFit.cover,
                      fadeInDuration: Duration.zero,
                      fadeOutDuration: Duration.zero,
                      placeholder: (_, _) => const SizedBox.shrink(),
                      errorWidget: (_, _, _) => const SizedBox.shrink(),
                    ),
                  ),
                ),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: <Color>[
                      tint.withValues(alpha: 0.40),
                      tint.withValues(alpha: 0.76),
                      tint,
                    ],
                    stops: const <double>[0, 0.34, 1],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
