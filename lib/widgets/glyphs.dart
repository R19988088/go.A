/// The handful of glyphs the app needs, drawn by hand so the icons stay crisp
/// at every density and the build does not pull in an icon pack. Every path
/// matches the Compose `Glyphs.kt` coordinates exactly.
library;

import 'package:flutter/widgets.dart';

import '../theme/tokens.dart';

class _Glyph extends StatelessWidget {
  const _Glyph({
    required this.size,
    required this.color,
    required this.painter,
  });

  final double size;
  final Color color;
  final CustomPainter Function(Color color) painter;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: painter(color),
      isComplex: false,
    );
  }
}

class GlyphBack extends StatelessWidget {
  const GlyphBack({super.key, this.size = 20, this.color});

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) =>
      _Glyph(size: size, color: color ?? Tok.ink, painter: _BackPainter.new);
}

class _BackPainter extends CustomPainter {
  const _BackPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final paint = Paint()
      ..color = color
      ..strokeWidth = w * 0.09
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    canvas.drawLine(
      Offset(w * 0.62, h * 0.12),
      Offset(w * 0.22, h * 0.5),
      paint,
    );
    canvas.drawLine(
      Offset(w * 0.22, h * 0.5),
      Offset(w * 0.62, h * 0.88),
      paint,
    );
  }

  @override
  bool shouldRepaint(_BackPainter old) => old.color != color;
}

class GlyphSearch extends StatelessWidget {
  const GlyphSearch({super.key, this.size = 21, this.color});

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) =>
      _Glyph(size: size, color: color ?? Tok.ink, painter: _SearchPainter.new);
}

class _SearchPainter extends CustomPainter {
  const _SearchPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final paint = Paint()
      ..color = color
      ..strokeWidth = w * 0.085
      ..style = PaintingStyle.stroke;
    canvas.drawCircle(Offset(w * 0.42, w * 0.42), w * 0.33, paint);
    final line = Paint()
      ..color = color
      ..strokeWidth = w * 0.085
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(w * 0.67, w * 0.67),
      Offset(w * 0.92, w * 0.92),
      line,
    );
  }

  @override
  bool shouldRepaint(_SearchPainter old) => old.color != color;
}

class GlyphMore extends StatelessWidget {
  const GlyphMore({super.key, this.size = 21, this.color});

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) =>
      _Glyph(size: size, color: color ?? Tok.ink, painter: _MorePainter.new);
}

class _MorePainter extends CustomPainter {
  const _MorePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final paint = Paint()..color = color;
    for (final f in <double>[0.2, 0.5, 0.8]) {
      canvas.drawCircle(Offset(w * f, w * 0.5), w * 0.075, paint);
    }
  }

  @override
  bool shouldRepaint(_MorePainter old) => old.color != color;
}

class GlyphPlay extends StatelessWidget {
  const GlyphPlay({
    super.key,
    this.size = 16,
    this.color = const Color(0xFFFFFFFF),
  });

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) =>
      _Glyph(size: size, color: color, painter: _PlayPainter.new);
}

class _PlayPainter extends CustomPainter {
  const _PlayPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final path = Path()
      ..moveTo(w * 0.20, h * 0.10)
      ..lineTo(w * 0.88, h * 0.50)
      ..lineTo(w * 0.20, h * 0.90)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_PlayPainter old) => old.color != color;
}

class GlyphPause extends StatelessWidget {
  const GlyphPause({
    super.key,
    this.size = 16,
    this.color = const Color(0xFFFFFFFF),
  });

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) =>
      _Glyph(size: size, color: color, painter: _PausePainter.new);
}

class _PausePainter extends CustomPainter {
  const _PausePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final paint = Paint()..color = color;
    final radius = Radius.circular(w * 0.06);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.20, h * 0.12, w * 0.22, h * 0.76),
        radius,
      ),
      paint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.58, h * 0.12, w * 0.22, h * 0.76),
        radius,
      ),
      paint,
    );
  }

  @override
  bool shouldRepaint(_PausePainter old) => old.color != color;
}

class GlyphPrev extends StatelessWidget {
  const GlyphPrev({
    super.key,
    this.size = 22,
    this.color = const Color(0xFFFFFFFF),
  });

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) =>
      _Glyph(size: size, color: color, painter: _PrevPainter.new);
}

class _PrevPainter extends CustomPainter {
  const _PrevPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final paint = Paint()..color = color;
    canvas.drawRect(
      Rect.fromLTWH(w * 0.16, h * 0.16, w * 0.10, h * 0.68),
      paint,
    );
    final path = Path()
      ..moveTo(w * 0.86, h * 0.14)
      ..lineTo(w * 0.32, h * 0.50)
      ..lineTo(w * 0.86, h * 0.86)
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_PrevPainter old) => old.color != color;
}

class GlyphNext extends StatelessWidget {
  const GlyphNext({
    super.key,
    this.size = 22,
    this.color = const Color(0xFFFFFFFF),
  });

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) =>
      _Glyph(size: size, color: color, painter: _NextPainter.new);
}

class _NextPainter extends CustomPainter {
  const _NextPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final paint = Paint()..color = color;
    canvas.drawRect(
      Rect.fromLTWH(w * 0.74, h * 0.16, w * 0.10, h * 0.68),
      paint,
    );
    final path = Path()
      ..moveTo(w * 0.14, h * 0.14)
      ..lineTo(w * 0.68, h * 0.50)
      ..lineTo(w * 0.14, h * 0.86)
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_NextPainter old) => old.color != color;
}

class GlyphShuffle extends StatelessWidget {
  const GlyphShuffle({
    super.key,
    this.size = 20,
    this.color = const Color(0xFFFFFFFF),
  });

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) =>
      _Glyph(size: size, color: color, painter: _ShufflePainter.new);
}

class _ShufflePainter extends CustomPainter {
  const _ShufflePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final lw = w * 0.09;
    final paint = Paint()
      ..color = color
      ..strokeWidth = lw;
    canvas.drawLine(
      Offset(w * 0.08, h * 0.22),
      Offset(w * 0.30, h * 0.22),
      paint,
    );
    canvas.drawLine(
      Offset(w * 0.30, h * 0.22),
      Offset(w * 0.72, h * 0.78),
      paint,
    );
    canvas.drawLine(
      Offset(w * 0.30, h * 0.78),
      Offset(w * 0.72, h * 0.22),
      paint,
    );
    canvas.drawLine(
      Offset(w * 0.08, h * 0.78),
      Offset(w * 0.30, h * 0.78),
      paint,
    );
    canvas.drawLine(
      Offset(w * 0.72, h * 0.78),
      Offset(w * 0.90, h * 0.78),
      paint,
    );
    canvas.drawLine(
      Offset(w * 0.72, h * 0.22),
      Offset(w * 0.90, h * 0.22),
      paint,
    );
    final arrow = Path()
      ..moveTo(w * 0.92, h * 0.22 - w * 0.12)
      ..lineTo(w * 0.92, h * 0.22 + w * 0.12)
      ..lineTo(w * 0.72, h * 0.22)
      ..close();
    canvas.drawPath(arrow, paint..style = PaintingStyle.fill);
    final arrow2 = Path()
      ..moveTo(w * 0.92, h * 0.78 - w * 0.12)
      ..lineTo(w * 0.92, h * 0.78 + w * 0.12)
      ..lineTo(w * 0.72, h * 0.78)
      ..close();
    canvas.drawPath(arrow2, paint);
  }

  @override
  bool shouldRepaint(_ShufflePainter old) => old.color != color;
}

class GlyphRepeat extends StatelessWidget {
  const GlyphRepeat({
    super.key,
    this.size = 20,
    this.color = const Color(0xFFFFFFFF),
  });

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) =>
      _Glyph(size: size, color: color, painter: _RepeatPainter.new);
}

class _RepeatPainter extends CustomPainter {
  const _RepeatPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final lw = w * 0.09;
    final paint = Paint()
      ..color = color
      ..strokeWidth = lw;
    canvas.drawLine(
      Offset(w * 0.16, h * 0.24),
      Offset(w * 0.68, h * 0.24),
      paint,
    );
    canvas.drawLine(
      Offset(w * 0.68, h * 0.24),
      Offset(w * 0.68, h * 0.44),
      paint,
    );
    canvas.drawLine(
      Offset(w * 0.84, h * 0.76),
      Offset(w * 0.32, h * 0.76),
      paint,
    );
    canvas.drawLine(
      Offset(w * 0.32, h * 0.76),
      Offset(w * 0.32, h * 0.56),
      paint,
    );
    final a1 = Path()
      ..moveTo(w * 0.60, h * 0.44)
      ..lineTo(w * 0.76, h * 0.44)
      ..lineTo(w * 0.68, h * 0.58)
      ..close();
    paint.style = PaintingStyle.fill;
    canvas.drawPath(a1, paint);
    final a2 = Path()
      ..moveTo(w * 0.40, h * 0.56)
      ..lineTo(w * 0.24, h * 0.56)
      ..lineTo(w * 0.32, h * 0.42)
      ..close();
    canvas.drawPath(a2, paint);
  }

  @override
  bool shouldRepaint(_RepeatPainter old) => old.color != color;
}

class GlyphChevronDown extends StatelessWidget {
  const GlyphChevronDown({super.key, this.size = 22, this.color});

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) =>
      _Glyph(size: size, color: color ?? Tok.ink, painter: _ChevronPainter.new);
}

class _ChevronPainter extends CustomPainter {
  const _ChevronPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final paint = Paint()
      ..color = color
      ..strokeWidth = w * 0.09
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    canvas.drawLine(
      Offset(w * 0.20, h * 0.36),
      Offset(w * 0.50, h * 0.66),
      paint,
    );
    canvas.drawLine(
      Offset(w * 0.50, h * 0.66),
      Offset(w * 0.80, h * 0.36),
      paint,
    );
  }

  @override
  bool shouldRepaint(_ChevronPainter old) => old.color != color;
}

/// Small red progress ring around the capsule cover.
class Ring extends StatelessWidget {
  const Ring({
    super.key,
    required this.progress,
    this.size = 46,
    this.stroke = 3,
  });

  final double progress;
  final double size;
  final double stroke;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _RingPainter(progress.clamp(0.0, 1.0), stroke),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter(this.progress, this.stroke);

  final double progress;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final inset = stroke / 2;
    final rect = Rect.fromLTWH(
      inset,
      inset,
      size.width - stroke,
      size.height - stroke,
    );
    canvas.drawArc(
      rect,
      -1.5707963,
      6.2831853,
      false,
      Paint()
        ..color = Tok.red.withValues(alpha: 0.18)
        ..strokeWidth = stroke
        ..style = PaintingStyle.stroke,
    );
    canvas.drawArc(
      rect,
      -1.5707963,
      6.2831853 * progress,
      false,
      Paint()
        ..color = Tok.red
        ..strokeWidth = stroke
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.progress != progress || old.stroke != stroke;
}

/// A gamepad for the game-mode button: a wide body with a d-pad on the left
/// and two round buttons on the right, drawn with rounded strokes so it reads
/// at 20 dp without an icon font.
class GlyphGamepad extends StatelessWidget {
  const GlyphGamepad({super.key, this.size = 20, this.color});

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) =>
      _Glyph(size: size, color: color ?? Tok.ink, painter: _GamepadPainter.new);
}

class _GamepadPainter extends CustomPainter {
  const _GamepadPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final stroke = Paint()
      ..color = color
      ..strokeWidth = w * 0.06
      ..strokeJoin = StrokeJoin.round;
    final body = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(w * 0.03, w * 0.22, w * 0.94, w * 0.56),
          Radius.circular(w * 0.28),
        ),
      );
    canvas.drawPath(body, stroke..style = PaintingStyle.stroke);

    // D-pad: one vertical and one horizontal bar, not four arrow heads.
    final cross = Paint()
      ..color = color
      ..strokeWidth = w * 0.075
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(w * 0.28, w * 0.35),
      Offset(w * 0.28, w * 0.65),
      cross,
    );
    canvas.drawLine(
      Offset(w * 0.13, w * 0.50),
      Offset(w * 0.43, w * 0.50),
      cross,
    );

    final dot = Paint()..color = color;
    canvas.drawCircle(Offset(w * 0.66, w * 0.42), w * 0.055, dot);
    canvas.drawCircle(Offset(w * 0.80, w * 0.58), w * 0.055, dot);
  }

  @override
  bool shouldRepaint(_GamepadPainter old) => old.color != color;
}