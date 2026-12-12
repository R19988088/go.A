/// The two small overlays that hang off the top bar: the three-dot menu
/// (theme + settings) and the settings card (account + sign out), plus the
/// home-mode picker. They are hand-built rather than Material dialogs so they
/// keep the app's flat type and do not need a MaterialApp.
library;

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../data/appearance.dart';
import '../data/models.dart';
import '../data/session.dart';
import '../data/settings.dart';
import '../theme/tokens.dart';
import 'cover_art.dart';
import 'glyphs.dart';

/// The sheet's plate: white smoke rather than paint, so the blurred page
/// behind still tints it the way the bars are tinted.
Color get _popover =>
    Tok.dark ? const Color(0xE61E1E22) : const Color(0xE6FFFFFF);

Color get _hairline =>
    Tok.dark ? const Color(0x33FFFFFF) : const Color(0x14000000);

/// Opens the menu under the three dots. The caller owns the theme and account
/// state so the sheet itself stays stateless.
Future<void> showTopMenu(
  BuildContext context, {
  required Account? account,
  required bool dark,
  required VoidCallback onToggleTheme,
  required VoidCallback onSignOut,
  int? themeMode,
  ValueChanged<int>? onThemeMode,
  VoidCallback? onAppearance,
  bool gameMode = false,
  ValueChanged<bool>? onGameMode,
  required HomeMode mode,
  required ValueChanged<HomeMode> onMode,
}) {
  final root = context;
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'app-menu',
    barrierColor: const Color(0x33000000),
    transitionDuration: const Duration(milliseconds: 160),
    pageBuilder: (dialog, _, _) {
      final top = MediaQuery.paddingOf(dialog).top;
      return Stack(
        children: <Widget>[
          Positioned(
            top: top + 52,
            right: 10,
            child: _MenuCard(
              dark: dark,
              mode: mode,
              onMode: onMode,
              maxHeight: MediaQuery.sizeOf(dialog).height - top - 64,
              onTheme: () {
                Navigator.of(dialog).pop();
                onToggleTheme();
              },
              gameMode: gameMode,
              onGameMode: onGameMode == null
                  ? null
                  : () {
                      Navigator.of(dialog).pop();
                      onGameMode(!gameMode);
                    },
              onSettings: () async {
                Navigator.of(dialog).pop();
                await Future<void>.delayed(const Duration(milliseconds: 180));
                if (root.mounted) {
                  await showSettings(
                    root,
                    account: account,
                    onSignOut: onSignOut,
                    themeMode: themeMode,
                    onThemeMode: onThemeMode,
                    onAppearance: onAppearance,
                  );
                }
              },
            ),
          ),
        ],
      );
    },
    transitionBuilder: (context, animation, _, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, -0.03),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}

class _MenuCard extends StatelessWidget {
  const _MenuCard({
    required this.dark,
    required this.mode,
    required this.onMode,
    required this.maxHeight,
    required this.onTheme,
    required this.onSettings,
    required this.gameMode,
    this.onGameMode,
  });

  final bool dark;
  final HomeMode mode;
  final ValueChanged<HomeMode> onMode;
  final double maxHeight;
  final VoidCallback onTheme;
  final VoidCallback onSettings;
  final bool gameMode;

  /// Null hides the row entirely: a page that does not own the game state
  /// (or a test host) must not show a switch it cannot flip.
  final VoidCallback? onGameMode;

  void _pick(BuildContext context, HomeMode next) {
    Navigator.of(context).pop();
    if (next != mode) onMode(next);
  }

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(16);
    return Container(
      width: 224,
      constraints: BoxConstraints(maxHeight: maxHeight),
      // The same liquid glass as the bars, cut with a plain backdrop blur:
      // the sheet's height follows its rows, so it cannot carry the fixed
      // lens rectangle [GlassLens] needs.
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 28,
            offset: Offset(0, 12),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 26, sigmaY: 26),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: _popover,
              borderRadius: radius,
              border: Border.all(color: _hairline, width: 0.8),
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 2),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text('浏览', style: tokText(10.5, color: Tok.faint)),
                    ),
                  ),
                  _MenuRow(
                    leading: GlyphSparkle(size: 18, color: Tok.ink),
                    label: '为你推荐',
                    trailing: mode == HomeMode.recommend
                        ? const GlyphCheck()
                        : const SizedBox.shrink(),
                    onTap: () => _pick(context, HomeMode.recommend),
                  ),
                  _MenuRow(
                    leading: GlyphRadio(size: 18, color: Tok.ink),
                    label: '私人 FM',
                    trailing: mode == HomeMode.fm
                        ? const GlyphCheck()
                        : const SizedBox.shrink(),
                    onTap: () => _pick(context, HomeMode.fm),
                  ),
                  _MenuRow(
                    leading: GlyphCharts(size: 18, color: Tok.ink),
                    label: '排行榜',
                    trailing: mode == HomeMode.charts
                        ? const GlyphCheck()
                        : const SizedBox.shrink(),
                    onTap: () => _pick(context, HomeMode.charts),
                  ),
                  _MenuRow(
                    leading: GlyphLibrary(size: 18, color: Tok.ink),
                    label: '资料库',
                    trailing: mode == HomeMode.library
                        ? const GlyphCheck()
                        : const SizedBox.shrink(),
                    onTap: () => _pick(context, HomeMode.library),
                  ),
                  Container(height: 0.7, color: _hairline),
                  _MenuRow(
                    leading: _SunMoon(dark: dark),
                    label: dark ? '深色模式' : '浅色模式',
                    trailing: _MiniSwitch(value: !dark),
                    onTap: onTheme,
                  ),
                  if (onGameMode != null) ...<Widget>[
                    Container(height: 0.7, color: _hairline),
                    _MenuRow(
                      leading: GlyphGamepad(size: 18, color: Tok.ink),
                      label: '游戏模式',
                      trailing: _MiniSwitch(value: gameMode),
                      onTap: onGameMode!,
                    ),
                  ],
                  Container(height: 0.7, color: _hairline),
                  _MenuRow(
                    leading: const _SlidersIcon(),
                    label: '设置',
                    trailing: Text(
                      '›',
                      style: tokText(
                        20,
                        color: Tok.faint,
                        weight: FontWeight.w400,
                      ),
                    ),
                    onTap: onSettings,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({
    required this.leading,
    required this.label,
    required this.trailing,
    required this.onTap,
  });

  final Widget leading;
  final String label;
  final Widget trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: SizedBox(
        height: 50,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            children: <Widget>[
              SizedBox(width: 22, child: Center(child: leading)),
              const SizedBox(width: 11),
              Expanded(
                child: Text(label, style: tokText(14, color: Tok.ink)),
              ),
              trailing,
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniSwitch extends StatelessWidget {
  const _MiniSwitch({required this.value});

  final bool value;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 38,
      height: 22,
      decoration: BoxDecoration(
        color: value
            ? Tok.red
            : (Tok.dark ? const Color(0xFF3A3A40) : const Color(0xFFD6D6DB)),
        borderRadius: BorderRadius.circular(50),
      ),
      alignment: value ? Alignment.centerRight : Alignment.centerLeft,
      padding: const EdgeInsets.all(3),
      child: Container(
        width: 16,
        height: 16,
        decoration: const BoxDecoration(
          color: Color(0xFFFFFFFF),
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}

class _SunMoon extends StatelessWidget {
  const _SunMoon({required this.dark});

  final bool dark;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: const Size.square(18),
      painter: _SunMoonPainter(dark: dark, color: Tok.ink),
    );
  }
}

class _SunMoonPainter extends CustomPainter {
  const _SunMoonPainter({required this.dark, required this.color});

  final bool dark;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final paint = Paint()..color = color;
    if (!dark) {
      canvas.drawCircle(Offset(w * 0.5, w * 0.5), w * 0.24, paint);
      final stroke = Paint()
        ..color = color
        ..strokeWidth = w * 0.075
        ..strokeCap = StrokeCap.round;
      for (var i = 0; i < 8; i++) {
        final a = i * 3.1415926 / 4;
        final from = Offset(
          w * 0.5 + w * 0.36 * math.cos(a),
          w * 0.5 + w * 0.36 * math.sin(a),
        );
        final to = Offset(
          w * 0.5 + w * 0.47 * math.cos(a),
          w * 0.5 + w * 0.47 * math.sin(a),
        );
        canvas.drawLine(from, to, stroke);
      }
      return;
    }
    final full = Path()
      ..addOval(
        Rect.fromCircle(center: Offset(w * 0.5, w * 0.5), radius: w * 0.42),
      );
    final bite = Path()
      ..addOval(
        Rect.fromCircle(center: Offset(w * 0.68, w * 0.32), radius: w * 0.34),
      );
    canvas.drawPath(Path.combine(PathOperation.difference, full, bite), paint);
  }

  @override
  bool shouldRepaint(_SunMoonPainter old) =>
      old.dark != dark || old.color != color;
}

class _SlidersIcon extends StatelessWidget {
  const _SlidersIcon();

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: const Size.square(18),
      painter: _SlidersPainter(Tok.ink),
    );
  }
}

class _SlidersPainter extends CustomPainter {
  const _SlidersPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final stroke = Paint()
      ..color = color
      ..strokeWidth = w * 0.075
      ..strokeCap = StrokeCap.round;
    for (final y in <double>[0.27, 0.5, 0.73]) {
      canvas.drawLine(Offset(w * 0.12, w * y), Offset(w * 0.88, w * y), stroke);
    }
    final knob = Paint()..color = color;
    canvas.drawCircle(Offset(w * 0.32, w * 0.27), w * 0.11, knob);
    canvas.drawCircle(Offset(w * 0.68, w * 0.5), w * 0.11, knob);
    canvas.drawCircle(Offset(w * 0.42, w * 0.73), w * 0.11, knob);
  }

  @override
  bool shouldRepaint(_SlidersPainter old) => old.color != color;
}

/// Settings: account on top, then an Appearance section with every liquid
/// glass dial the reference project exposes, plus the container and highlight
/// values from the library, and the theme mode picker. The drop shadow is fixed
/// in the bar rather than exposed as a dial.
Future<void> showSettings(
  BuildContext context, {
  required Account? account,
  required VoidCallback onSignOut,
  int? themeMode,
  ValueChanged<int>? onThemeMode,
  VoidCallback? onAppearance,
}) {
  var mode = themeMode ?? SettingsStore.themeMode;
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'settings',
    barrierColor: const Color(0x66000000),
    transitionDuration: const Duration(milliseconds: 180),
    pageBuilder: (dialog, _, _) {
      final maxHeight = MediaQuery.sizeOf(dialog).height * 0.84;
      return Center(
        child: StatefulBuilder(
          builder: (context, setLocal) {
            void apply(VoidCallback change) {
              setLocal(() {
                change();
                GlassSettings.bump();
              });
              GlassSettings.save();
              onAppearance?.call();
            }

            void pickTheme(int next) {
              setLocal(() => mode = next);
              SettingsStore.saveTheme(next);
              onThemeMode?.call(next);
              if (onThemeMode == null) Tok.apply(next == 1);
            }

            return Container(
              width: 324,
              constraints: BoxConstraints(maxHeight: maxHeight),
              decoration: BoxDecoration(
                color: _popover,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: _hairline, width: 0.8),
                boxShadow: const <BoxShadow>[
                  BoxShadow(
                    color: Color(0x40000000),
                    blurRadius: 36,
                    offset: Offset(0, 16),
                  ),
                ],
              ),
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Text(
                        '设置',
                        style: tokText(
                          18,
                          weight: FontWeight.w700,
                          color: Tok.ink,
                        ),
                      ),
                      const Spacer(),
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => Navigator.of(dialog).pop(),
                        child: SizedBox(
                          width: 30,
                          height: 30,
                          child: Center(
                            child: Text(
                              '×',
                              style: tokText(20, color: Tok.faint),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _AccountCard(account: account),
                  const SizedBox(height: 16),
                  Container(height: 0.8, color: _hairline),
                  const SizedBox(height: 12),
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          _sectionLabel('外观'),
                          const SizedBox(height: 2),
                          Text(
                            '液态玻璃与主题，改动立即生效。',
                            style: tokText(11, color: Tok.faint),
                          ),
                          const SizedBox(height: 14),
                          _label('主题'),
                          const SizedBox(height: 7),
                          _ThemePicker(value: mode, onPick: pickTheme),
                          const SizedBox(height: 16),
                          _label('液态玻璃'),
                          const SizedBox(height: 8),
                          _StepperRow(
                            label: '圆角',
                            value: (GlassSettings.corner * 33).round(),
                            min: 0,
                            max: 33,
                            unit: ' dp',
                            onChanged: (v) =>
                                apply(() => GlassSettings.corner = v / 33),
                          ),
                          _StepperRow(
                            label: '模糊',
                            value: GlassSettings.blur.round(),
                            min: 0,
                            max: 24,
                            unit: ' dp',
                            onChanged: (v) =>
                                apply(() => GlassSettings.blur = v.toDouble()),
                          ),
                          _StepperRow(
                            label: '内侧折射半径',
                            value: (GlassSettings.height * 66).round(),
                            min: 0,
                            max: 33,
                            unit: ' dp',
                            onChanged: (v) =>
                                apply(() => GlassSettings.height = v / 66),
                          ),
                          _StepperRow(
                            label: '折射强度',
                            value: (GlassSettings.amount * 66).round(),
                            min: 0,
                            max: 66,
                            unit: ' dp',
                            onChanged: (v) =>
                                apply(() => GlassSettings.amount = v / 66),
                          ),
                          _StepperRow(
                            label: '色散',
                            value: (GlassSettings.chroma * 100).round(),
                            min: 0,
                            max: 100,
                            unit: '%',
                            onChanged: (v) =>
                                apply(() => GlassSettings.chroma = v / 100),
                          ),
                          _StepperRow(
                            label: '饱和度',
                            value: (GlassSettings.saturation * 100).round(),
                            min: 0,
                            max: 200,
                            unit: '%',
                            onChanged: (v) =>
                                apply(() => GlassSettings.saturation = v / 100),
                          ),
                          _StepperRow(
                            label: '亮度',
                            value: (GlassSettings.brightness * 100).round(),
                            min: -100,
                            max: 100,
                            unit: '%',
                            onChanged: (v) =>
                                apply(() => GlassSettings.brightness = v / 100),
                          ),
                          _StepperRow(
                            label: '字体亮度',
                            value: (GlassSettings.textBrightness * 100).round(),
                            min: -100,
                            max: 100,
                            unit: '%',
                            onChanged: (v) => apply(
                              () => GlassSettings.textBrightness = v / 100,
                            ),
                          ),
                          _StepperRow(
                            label: '玻璃不透明度',
                            value: (GlassSettings.opacity * 100).round(),
                            min: 0,
                            max: 100,
                            unit: '%',
                            onChanged: (v) =>
                                apply(() => GlassSettings.opacity = v / 100),
                          ),
                          _StepperRow(
                            label: '高光',
                            value: (GlassSettings.highlight * 100).round(),
                            min: 0,
                            max: 100,
                            unit: '%',
                            onChanged: (v) =>
                                apply(() => GlassSettings.highlight = v / 100),
                          ),
                          _StepperRow(
                            label: '轮廓光',
                            value: (GlassSettings.rim * 100).round(),
                            min: 0,
                            max: 100,
                            unit: '%',
                            onChanged: (v) =>
                                apply(() => GlassSettings.rim = v / 100),
                          ),
                          const SizedBox(height: 2),
                          _SwitchRow(
                            label: '边缘折射',
                            note: '整屏四周那圈液态玻璃，关掉就是满屏不留边',
                            value: GlassSettings.edge,
                            onChanged: (v) =>
                                apply(() => GlassSettings.edge = v),
                          ),
                          _StepperRow(
                            label: '边缘折射强度',
                            value: GlassSettings.edgePull.round(),
                            min: 0,
                            max: 100,
                            unit: '%',
                            onChanged: (v) => apply(
                              () => GlassSettings.edgePull = v.toDouble(),
                            ),
                          ),
                          _SwitchRow(
                            label: '顶部模糊',
                            note: '状态栏下那层磨砂，关掉就是清透的玻璃',
                            value: GlassSettings.topBlur,
                            onChanged: (v) =>
                                apply(() => GlassSettings.topBlur = v),
                          ),
                          _SwitchRow(
                            label: '顶部渐变',
                            note: '状态栏下方那层白雾，关掉就是纯玻璃',
                            value: GlassSettings.topHaze,
                            onChanged: (v) =>
                                apply(() => GlassSettings.topHaze = v),
                          ),
                          _StepperRow(
                            label: '状态栏底色',
                            value: (GlassSettings.topHazeOpacity * 100).round(),
                            min: 0,
                            max: 100,
                            unit: '%',
                            onChanged: (v) => apply(
                              () => GlassSettings.topHazeOpacity = v / 100,
                            ),
                          ),
                          _SwitchRow(
                            label: '深度增强',
                            note: '沿法线再推一次，边缘更厚',
                            value: GlassSettings.depth,
                            onChanged: (v) =>
                                apply(() => GlassSettings.depth = v),
                          ),
                          const SizedBox(height: 10),
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              setLocal(GlassSettings.reset);
                              GlassSettings.save();
                              onAppearance?.call();
                            },
                            child: SizedBox(
                              height: 38,
                              child: Row(
                                children: <Widget>[
                                  Text(
                                    '恢复参考默认',
                                    style: tokText(
                                      12.5,
                                      weight: FontWeight.w600,
                                      color: Tok.muted,
                                    ),
                                  ),
                                  const Spacer(),
                                  Text(
                                    '重置',
                                    style: tokText(12, color: Tok.faint),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Container(height: 0.8, color: _hairline),
                          if (account != null)
                            GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () {
                                Navigator.of(dialog).pop();
                                onSignOut();
                              },
                              child: SizedBox(
                                height: 48,
                                child: Center(
                                  child: Text(
                                    '退出登录',
                                    style: tokText(
                                      14,
                                      weight: FontWeight.w600,
                                      color: Tok.red,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      );
    },
    transitionBuilder: (context, animation, _, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.94, end: 1).animate(curved),
          child: child,
        ),
      );
    },
  );
}

Widget _sectionLabel(String text) => Padding(
  padding: const EdgeInsets.only(top: 2, bottom: 4),
  child: Text(
    text,
    style: tokText(13, weight: FontWeight.w700, color: Tok.ink),
  ),
);

Widget _label(String text) => Text(
  text,
  style: tokText(12, weight: FontWeight.w600, color: Tok.muted),
);

class _ThemePicker extends StatelessWidget {
  const _ThemePicker({required this.value, required this.onPick});

  final int value;
  final ValueChanged<int> onPick;

  @override
  Widget build(BuildContext context) {
    const labels = <String>['浅色', '深色', '跟随系统'];
    return Row(
      children: <Widget>[
        for (var i = 0; i < labels.length; i++) ...<Widget>[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onPick(i),
              child: Container(
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: value == i
                      ? Tok.red
                      : (Tok.dark
                            ? const Color(0xFF2A2A2E)
                            : const Color(0xFFF3F3F5)),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  labels[i],
                  style: tokText(
                    12,
                    weight: FontWeight.w600,
                    color: value == i ? const Color(0xFFFFFFFF) : Tok.muted,
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// One dial: the label, then a pill with a step down, the value, and a step up.
/// The pill is also a scrubber — dragging it left or right crosses the range
/// without lifting a finger — while a vertical drag anywhere on it still moves
/// the sheet, because the recognizers settle that in the gesture arena.
class _StepperRow extends StatefulWidget {
  const _StepperRow({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.unit,
    required this.onChanged,
  });

  final String label;
  final int value;
  final int min;
  final int max;
  final String unit;
  final ValueChanged<int> onChanged;

  @override
  State<_StepperRow> createState() => _StepperRowState();
}

class _StepperRowState extends State<_StepperRow> {
  /// Left-over drag distance that has not yet become a whole step.
  double _carry = 0;

  void _step(int delta) {
    final next = (widget.value + delta).clamp(widget.min, widget.max);
    if (next != widget.value) widget.onChanged(next);
  }

  void _scrub(double dx) {
    final span = widget.max - widget.min;
    if (span <= 0) return;
    // One pill of travel is the whole range, so the feel is the same for a
    // 0–24 blur dial and a 0–200 saturation dial.
    final perStep = 176 / span;
    _carry += dx;
    final steps = (_carry / perStep).truncate();
    if (steps == 0) return;
    _carry -= steps * perStep;
    _step(steps);
  }

  @override
  Widget build(BuildContext context) {
    final canDown = widget.value > widget.min;
    final canUp = widget.value < widget.max;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 92,
            child: Text(widget.label, style: tokText(12.5, color: Tok.ink)),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onHorizontalDragStart: (_) => _carry = 0,
              onHorizontalDragUpdate: (details) => _scrub(details.delta.dx),
              child: Container(
                height: 36,
                decoration: BoxDecoration(
                  color: Tok.dark
                      ? const Color(0xFF26262A)
                      : const Color(0xFFF7F7F9),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: Tok.dark
                        ? const Color(0x22FFFFFF)
                        : const Color(0x14000000),
                    width: 0.8,
                  ),
                ),
                child: Row(
                  children: <Widget>[
                    _StepButton(
                      glyph: '‹',
                      enabled: canDown,
                      onTap: () => _step(-1),
                    ),
                    Expanded(
                      child: Text(
                        '${widget.value}${widget.unit}',
                        textAlign: TextAlign.center,
                        style:
                            tokText(
                              12,
                              color: Tok.ink,
                              weight: FontWeight.w500,
                            ).copyWith(
                              fontFeatures: const <FontFeature>[
                                FontFeature.tabularFigures(),
                              ],
                            ),
                      ),
                    ),
                    _StepButton(
                      glyph: '›',
                      enabled: canUp,
                      onTap: () => _step(1),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({
    required this.glyph,
    required this.enabled,
    required this.onTap,
  });

  final String glyph;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: enabled ? onTap : null,
      child: SizedBox(
        width: 38,
        height: 36,
        child: Center(
          child: Text(
            glyph,
            style: tokText(
              18,
              color: enabled ? Tok.muted : Tok.faint.withValues(alpha: 0.45),
              weight: FontWeight.w400,
            ),
          ),
        ),
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.label,
    required this.note,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final String note;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => onChanged(!value),
      child: SizedBox(
        height: 38,
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Text(label, style: tokText(12.5, color: Tok.ink)),
                  Text(note, style: tokText(10.5, color: Tok.faint)),
                ],
              ),
            ),
            _MiniSwitch(value: value),
          ],
        ),
      ),
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({required this.account});

  final Account? account;

  @override
  Widget build(BuildContext context) {
    final who = account;
    if (who == null) {
      return Row(
        children: <Widget>[
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(color: Tok.chip, shape: BoxShape.circle),
            alignment: Alignment.center,
            child: GlyphPlay(size: 16, color: Tok.faint),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('未登录', style: tokText(16, weight: FontWeight.w700)),
                const SizedBox(height: 3),
                Text('登录后同步你的资料库', style: tokText(11.5, color: Tok.faint)),
              ],
            ),
          ),
        ],
      );
    }
    return Row(
      children: <Widget>[
        if (who.avatar.isNotEmpty)
          CoverArt(
            url: who.avatar,
            seed: who.nickname,
            size: 52,
            circle: true,
            decodeWidth: 180,
          )
        else
          Container(
            width: 52,
            height: 52,
            decoration: const BoxDecoration(
              color: Tok.red,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Text(
              who.initial,
              style: tokText(
                20,
                weight: FontWeight.w700,
                color: const Color(0xFFFFFFFF),
              ),
            ),
          ),
        const SizedBox(width: 13),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                who.nickname,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tokText(16, weight: FontWeight.w700),
              ),
              const SizedBox(height: 3),
              Text(
                '网易云音乐 · UID ${who.userId}',
                style: tokText(11.5, color: Tok.faint),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
