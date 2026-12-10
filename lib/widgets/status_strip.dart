/// The row the app draws in place of the system status bar: the time on the
/// left, one battery cell on the right. The system strip is hidden in
/// [MainActivity], so nothing else is printed up there — no operator name, no
/// signal towers, no notification glyphs.
library;

import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../data/platform.dart';
import '../theme/tokens.dart';

class StatusStrip extends StatefulWidget {
  const StatusStrip({super.key, required this.height, required this.dark});

  final double height;
  final bool dark;

  @override
  State<StatusStrip> createState() => _StatusStripState();
}

class _StatusStripState extends State<StatusStrip> {
  Timer? _clock;
  int _level = -1;
  bool _charging = false;
  String _time = '';

  @override
  void initState() {
    super.initState();
    _time = _readClock();
    _scheduleTick();
    _readBattery();
    _battery = Timer.periodic(
      const Duration(seconds: 60),
      (_) => _readBattery(),
    );
    SchedulerBinding.instance.addPostFrameCallback((_) => _readBattery());
  }

  Timer? _battery;

  /// Fires on the minute boundary rather than every second: the label only has
  /// minutes in it, and a second-aligned timer keeps the change crisp.
  void _scheduleTick() {
    final now = DateTime.now();
    final wait = Duration(
      seconds: 60 - now.second,
      milliseconds: -now.millisecond,
    );
    _clock = Timer(wait, () {
      if (!mounted) return;
      setState(() => _time = _readClock());
      _scheduleTick();
    });
  }

  String _readClock() {
    final now = DateTime.now();
    final h = now.hour.toString().padLeft(2, '0');
    final m = now.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  Future<void> _readBattery() async {
    final read = await PlatformBridge.battery();
    if (!mounted || read == null) return;
    if (read.$1 != _level || read.$2 != _charging) {
      setState(() {
        _level = read.$1;
        _charging = read.$2;
      });
    }
  }

  @override
  void dispose() {
    _clock?.cancel();
    _battery?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // The scrim under this row is black in both themes, so the row is always
    // white — a dark clock would vanish on it.
    const ink = Color(0xF2FFFFFF);
    return IgnorePointer(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 22),
        child: SizedBox(
          height: widget.height,
          child: Row(
            children: <Widget>[
              Text(
                _time,
                style: tokText(14, weight: FontWeight.w700, color: ink).copyWith(
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                  shadows: const <Shadow>[
                    Shadow(color: Color(0x99000000), blurRadius: 6),
                  ],
                ),
              ),
              const Spacer(),
              if (_level >= 0)
                _BatteryCell(
                  level: _level,
                  charging: _charging,
                  color: ink,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One cell, drawn rather than an icon font: an outline, a cap and a fill that
/// shrinks with the charge. Below 20% it turns the app's red.
class _BatteryCell extends StatelessWidget {
  const _BatteryCell({
    required this.level,
    required this.charging,
    required this.color,
  });

  final int level;
  final bool charging;
  final Color color;

  static const double _w = 24;
  static const double _h = 12;

  @override
  Widget build(BuildContext context) {
    final low = level <= 20 && !charging;
    final fill = low ? Tok.red : color;
    return SizedBox(
      width: _w + 3,
      height: _h,
      child: CustomPaint(
        painter: _CellPainter(level: level.clamp(0, 100), fill: fill),
      ),
    );
  }
}

class _CellPainter extends CustomPainter {
  const _CellPainter({required this.level, required this.fill});

  final int level;
  final Color fill;

  @override
  void paint(Canvas canvas, Size size) {
    final body = Rect.fromLTWH(0.6, 0.6, size.width - 3.2, size.height - 1.2);
    final radius = Radius.circular(3.2);
    final outline = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..color = fill.withValues(alpha: 0.55);
    canvas.drawRRect(
      RRect.fromRectAndRadius(body, radius),
      outline,
    );
    // The nub on the right end.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(body.right + 0.6, size.height * 0.32, 1.8, size.height * 0.36),
        const Radius.circular(1),
      ),
      Paint()..color = fill.withValues(alpha: 0.55),
    );
    final inset = body.deflate(2.2);
    final width = inset.width * level / 100;
    if (width <= 0.4) return;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(inset.left, inset.top, width, inset.height),
        const Radius.circular(1.6),
      ),
      Paint()..color = fill,
    );
  }

  @override
  bool shouldRepaint(_CellPainter old) =>
      old.level != level || old.fill != fill;
}
