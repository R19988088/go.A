/// The white top edge: the live page is blurred by the GPU right where it sits,
/// hardest at the status bar and softer where the white fades out. The filter
/// samples the same frame's layer tree through `BackdropFilter`; nothing is
/// copied to a bitmap and sampled later, so the blur follows every scroll frame.
library;

import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import 'glass.dart';

class TopBlur extends StatefulWidget {
  const TopBlur({
    super.key,
    required this.height,
    required this.dark,
    this.haze = true,
    this.blur = true,
  });

  final double height;
  final bool dark;

  /// The white (or black) wash itself.
  final bool haze;

  /// The frosted pass on the strip. It is the one thing here that is not just
  /// paint: with it off the status bar sits on the covers untouched and the top
  /// bar reads them through its own lens only.
  final bool blur;

  @override
  State<TopBlur> createState() => _TopBlurState();
}

class _TopBlurState extends State<TopBlur> {
  final List<ui.FragmentShader> _shaders = <ui.FragmentShader>[];
  ui.ImageFilter? _filter;
  double _builtHeight = -1;
  double _builtDpr = -1;

  @override
  void dispose() {
    for (final shader in _shaders) {
      shader.dispose();
    }
    super.dispose();
  }

  void _ensure(double dpr) {
    if (_filter != null && _builtHeight == widget.height && _builtDpr == dpr) {
      return;
    }
    for (final shader in _shaders) {
      shader.dispose();
    }
    _shaders.clear();
    final horizontal = GlassShaders.blurShader(
      dpr: dpr,
      height: widget.height,
      horizontal: true,
    );
    final vertical = GlassShaders.blurShader(
      dpr: dpr,
      height: widget.height,
      horizontal: false,
    );
    if (horizontal == null || vertical == null) {
      _filter = null;
    } else {
      _shaders.add(horizontal);
      _shaders.add(vertical);
      _filter = ui.ImageFilter.compose(
        inner: ui.ImageFilter.shader(horizontal),
        outer: ui.ImageFilter.shader(vertical),
      );
    }
    _builtHeight = widget.height;
    _builtDpr = dpr;
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.blur && !widget.haze) return const SizedBox.shrink();
    final dpr = MediaQuery.devicePixelRatioOf(context);
    if (widget.blur) _ensure(dpr);
    final filter = widget.blur ? _filter : null;
    return IgnorePointer(
      child: SizedBox(
        height: widget.height,
        width: double.infinity,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            if (filter != null)
              ClipRect(
                child: BackdropFilter(
                  filter: filter,
                  child: const ColoredBox(color: Color(0x00000000)),
                ),
              ),
            if (widget.haze)
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: widget.dark
                        ? const <Color>[
                            Color(0xCC0D0D0F), // 0.80
                            Color(0x990D0D0F), // 0.60
                            Color(0x330D0D0F), // 0.20
                            Color(0x000D0D0F), // 0
                          ]
                        : const <Color>[
                            Color(0xB3FFFFFF), // 0.70
                            Color(0x6BFFFFFF), // 0.42
                            Color(0x24FFFFFF), // 0.14
                            Color(0x00FFFFFF), // 0
                          ],
                    stops: const <double>[0, 0.50, 0.78, 1],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
